import Foundation
import Observation
import OSLog

// MARK: - Errore di accesso al file (prima della lettura del contenuto)

nonisolated enum ImportFileAccessError: Error, Equatable, Sendable {
    case unreadable
}

// MARK: - Messaggio d'errore per l'utente (§6.3: messaggio umano + dettagli senza dati personali)

nonisolated struct ImportFailure: Equatable, Sendable {
    /// Frase già localizzata da mostrare all'utente.
    let message: String
    /// Codice tecnico copiabile: solo nomi di casi e conteggi, mai contenuti del file.
    let code: String

    static func from(_ error: Error) -> ImportFailure {
        switch error {
        case let error as ImportReadError:
            return fromRead(error)
        case let error as ImportApplyError:
            return fromApply(error)
        case ImportPlanError.replaceNotSupportedForCSV:
            return ImportFailure(
                message: L("Con un file CSV puoi solo aggiungere ai dati esistenti."),
                code: "IMP-PLAN-replaceNotSupportedForCSV"
            )
        case is ImportFileAccessError:
            return ImportFailure(message: L("Non è stato possibile aprire il file."), code: "IMP-FILE-unreadable")
        default:
            return ImportFailure(
                message: L("Qualcosa è andato storto. Nulla è cambiato."),
                code: "IMP-OTHER-\(String(describing: type(of: error)))"
            )
        }
    }

    private static func fromRead(_ error: ImportReadError) -> ImportFailure {
        switch error {
        case let .fileTooLarge(bytes, limit):
            return ImportFailure(
                message: L("Il file è troppo grande (massimo 50 MB)."),
                code: "IMP-READ-fileTooLarge bytes=\(bytes) limit=\(limit)"
            )
        case let .tooManyRows(rows, limit):
            return ImportFailure(
                message: L("Il file ha troppe righe (massimo 50.000)."),
                code: "IMP-READ-tooManyRows rows=\(rows) limit=\(limit)"
            )
        case let .unsupportedFutureVersion(version):
            return ImportFailure(
                message: L("Il file viene da una versione più recente dell'app: aggiorna l'app e riprova."),
                code: "IMP-READ-unsupportedFutureVersion version=\(version)"
            )
        case .emptyFile:
            return unreadable(code: "IMP-READ-emptyFile")
        case .unreadableEncoding:
            return ImportFailure(
                message: L("File non leggibile: la codifica del testo non è supportata. Salvalo in UTF-8 e riprova. Nulla è cambiato."),
                code: "IMP-READ-unreadableEncoding"
            )
        case .malformedJSON:
            return unreadable(code: "IMP-READ-malformedJSON")
        case .unrecognizedFormat:
            return unreadable(code: "IMP-READ-unrecognizedFormat")
        }
    }

    private static func unreadable(code: String) -> ImportFailure {
        ImportFailure(
            message: L("File non leggibile: serve un backup JSON o un CSV esportato da quest'app. Nulla è cambiato."),
            code: code
        )
    }

    private static func fromApply(_ error: ImportApplyError) -> ImportFailure {
        let message: String
        switch error {
        case .demoModeNotAllowed:
            message = L("Importazione non disponibile in modalità demo.")
        case .readOnlyAccess:
            message = Bundle.main.localizedString(forKey: "store_intent_requires_full", value: "Per aggiungere movimenti serve Bucktrail completo.", table: nil)
        case .volatileStoreNotAllowed:
            message = L("Importazione non disponibile: l'archivio dei dati non si è aperto correttamente. Riavvia l'app.")
        case .advancedProtectionLocked:
            message = L("Importazione non disponibile: prima sblocca la Protezione avanzata.")
        case .advancedProtectionTransitionInProgress:
            message = L("Importazione non disponibile mentre la Protezione avanzata si attiva o si disattiva. Riprova al termine.")
        case .accountClosing:
            message = L("Importazione non disponibile durante la chiusura dell'account.")
        case .syncInProgressTimeout:
            message = L("Sincronizzazione in corso. Riprova tra poco.")
        case .operationAlreadyInProgress:
            message = L("C'è già un'importazione in corso.")
        case .insufficientDiskSpace:
            message = L("Serve spazio per la copia di sicurezza: libera spazio sul telefono e riprova.")
        case .backupWriteFailed:
            message = L("Non è stato possibile creare la copia di sicurezza. Nulla è cambiato.")
        case .backupMissing:
            message = L("La copia di sicurezza non è più disponibile: impossibile annullare.")
        case .persistenceFailed:
            message = L("Salvataggio non riuscito. Nulla è cambiato.")
        case .noUndoAvailable:
            message = L("Nessuna importazione recente da annullare.")
        case .undoExpired:
            message = L("Sono passati più di 7 giorni: l'importazione non si può più annullare.")
        }
        return ImportFailure(message: message, code: "IMP-APPLY-\(error)")
    }
}

nonisolated private func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

// MARK: - View model del flusso di import (§6.1–6.3)

@MainActor
@Observable
final class ImportFlowModel {
    enum Phase: Equatable {
        case idle
        case reading
        case preview
        case applying
        case undoing
        case failed(ImportFailure)
    }

    private(set) var phase: Phase = .idle
    private(set) var fileName = ""
    private(set) var file: ImportFile?
    private(set) var appSnapshot: ImportAppSnapshot?
    private(set) var plan: ImportPlan?
    private(set) var options: ImportOptions
    private(set) var isPlanning = false
    /// Motivo per cui l'import non è disponibile (casi 21, 22), già localizzato.
    private(set) var unavailableReason: String?
    /// Solo data e modalità dell'ultimo import (S-71s4): il diario completo si legge solo per Annulla.
    private(set) var activeJournal: ImportJournalHeader?
    /// Esito dell'ultima applicazione, per il banner (8 s) in Impostazioni.
    private(set) var bannerResult: ImportApplyResult?
    /// Dati per la conferma di Annulla (casi 25, 26).
    private(set) var undoPreview: ImportUndoPreview?
    /// Messaggio (successo o errore) mostrato nella sezione Dati dopo un Annulla.
    private(set) var sectionMessage: String?
    private(set) var sectionFailure: ImportFailure?

    var isPreviewPresented = false

    private let applier: ImportApplier
    private let userEmail: () -> String?
    private let currencyCode: () -> String
    private var loadTask: Task<Void, Never>?
    private var planTask: Task<Void, Never>?
    private var planGeneration = 0
    private var journalTask: Task<Void, Never>?
    private var journalGeneration = 0

    init(
        applier: ImportApplier,
        userEmail: @escaping () -> String?,
        currencyCode: @escaping () -> String
    ) {
        self.applier = applier
        self.userEmail = userEmail
        self.currencyCode = currencyCode
        self.options = ImportLocalization.defaultOptions(mode: .add)
    }

    /// UI bloccata durante applicazione e annullamento (non annullabili).
    var isBusy: Bool { phase == .applying || phase == .undoing }

    var isAppEmpty: Bool { appSnapshot?.isEmpty ?? true }

    var canChooseReplace: Bool { file?.format != .csv }

    /// Numero mostrato nel pulsante «Importa N movimenti».
    var transactionsToImportCount: Int {
        guard let plan else { return 0 }
        return plan.transactionsToCreate.count + plan.transactionsToUpdate.count
    }

    var canApply: Bool {
        phase == .preview && !isPlanning && (plan?.hasAnyChanges ?? false)
    }

    // MARK: Disponibilità e diario

    /// Chiamata a ogni apertura delle Impostazioni: la disponibilità è immediata, il diario si legge in background.
    func refresh() {
        refreshEligibility()
        journalTask?.cancel()
        journalTask = Task { [weak self] in
            await self?.reloadJournal()
        }
    }

    private func refreshEligibility() {
        do {
            try applier.checkEligibility()
            unavailableReason = nil
        } catch {
            unavailableReason = ImportFailure.from(error).message
        }
    }

    /// Rilegge l'intestazione del diario fuori dal main thread; vince sempre l'ultima lettura avviata.
    func reloadJournal() async {
        journalGeneration += 1
        let generation = journalGeneration
        let header = await applier.activeJournalHeader()
        guard generation == journalGeneration else { return }
        activeJournal = header
    }

    /// Dopo Applica/Annulla: aspetta la rilettura così lo stato è già aggiornato al ritorno.
    private func refreshAndWait() async {
        journalTask?.cancel()
        journalTask = nil
        refreshEligibility()
        await reloadJournal()
    }

    // MARK: Lettura e pianificazione (fuori dal main thread, annullabile)

    func load(url: URL) {
        startLoading(fileName: url.lastPathComponent) {
            try await Self.readFileData(at: url)
        }
    }

    func load(data: Data, fileName: String) {
        startLoading(fileName: fileName) { data }
    }

    /// Errore prima della lettura (es. selettore file fallito): mostrato nel foglio.
    func showFailure(_ error: Error) {
        guard !isBusy else { return }
        resetPreview()
        phase = .failed(ImportFailure.from(error))
        isPreviewPresented = true
    }

    func cancel() {
        guard !isBusy else { return }
        loadTask?.cancel()
        planTask?.cancel()
        loadTask = nil
        planTask = nil
        resetPreview()
        isPreviewPresented = false
    }

    private func startLoading(fileName: String, data: @escaping @Sendable () async throws -> Data) {
        guard !isBusy else { return }
        loadTask?.cancel()
        planTask?.cancel()
        resetPreview()
        self.fileName = fileName
        sectionMessage = nil
        sectionFailure = nil
        phase = .reading
        isPreviewPresented = true

        let email = userEmail()
        let currency = currencyCode()
        let startOptions = ImportLocalization.defaultOptions(mode: .add)
        loadTask = Task { [weak self] in
            do {
                let raw = try await data()
                try Task.checkCancellation()
                let parsed = try await ImportReader.readAsync(data: raw)
                try Task.checkCancellation()
                guard let self else { return }
                let snapshot = try await self.applier.snapshotApp(userEmail: email, currencyCode: currency)
                try Task.checkCancellation()
                let plan = try await Self.makePlan(file: parsed, app: snapshot, options: startOptions)
                try Task.checkCancellation()
                self.file = parsed
                self.appSnapshot = snapshot
                self.options = startOptions
                self.plan = plan
                self.phase = .preview
            } catch is CancellationError {
                return
            } catch {
                guard let self, !Task.isCancelled else { return }
                Logger.persistence.info("ImportFlow: lettura fallita (\(ImportFailure.from(error).code, privacy: .public))")
                self.phase = .failed(ImportFailure.from(error))
            }
        }
    }

    private func resetPreview() {
        file = nil
        appSnapshot = nil
        plan = nil
        isPlanning = false
        options = ImportLocalization.defaultOptions(mode: .add)
        phase = .idle
    }

    nonisolated static func readFileData(
        at url: URL,
        maxBytes: Int = ImportLimits.maxFileBytes,
        fileSize: @escaping @Sendable (URL) -> Int? = { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize }
    ) async throws -> Data {
        try Task.checkCancellation()
        let reader = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            // §9: rifiuto prima di leggere tutto il file.
            if let size = fileSize(url), size > maxBytes {
                throw ImportReadError.fileTooLarge(bytes: size, limit: maxBytes)
            }
            try Task.checkCancellation()
            // S-71s5: anche senza dimensione nota si legge a blocchi e ci si ferma appena si supera il limite.
            let data = try readLimited(at: url, maxBytes: maxBytes)
            try Task.checkCancellation()
            return data
        }
        return try await withTaskCancellationHandler {
            try await reader.value
        } onCancel: {
            reader.cancel()
        }
    }

    /// Legge al massimo `maxBytes` (+1 blocco per accorgersi del superamento), mai l'intero file se è troppo grande.
    nonisolated static func readLimited(
        at url: URL,
        maxBytes: Int,
        chunkSize: Int = 1_048_576
    ) throws -> Data {
        let handle: FileHandle
        do {
            handle = try FileHandle(forReadingFrom: url)
        } catch {
            throw ImportFileAccessError.unreadable
        }
        defer { try? handle.close() }
        var data = Data()
        while true {
            try Task.checkCancellation()
            let chunk: Data?
            do {
                chunk = try handle.read(upToCount: max(1, chunkSize))
            } catch {
                throw ImportFileAccessError.unreadable
            }
            guard let chunk, !chunk.isEmpty else { break }
            if chunk.count > maxBytes - data.count {
                throw ImportReadError.fileTooLarge(bytes: data.count + chunk.count, limit: maxBytes)
            }
            data.append(chunk)
        }
        return data
    }

    nonisolated static func makePlan(
        file: ImportFile,
        app: ImportAppSnapshot,
        options: ImportOptions
    ) async throws -> ImportPlan {
        try await Task.detached(priority: .userInitiated) {
            try ImportPlanner.plan(file: file, app: app, options: options)
        }.value
    }

    // MARK: Scelte nell'anteprima

    func setMode(_ mode: ImportMode) {
        guard mode != options.mode, !(mode == .replace && !canChooseReplace) else { return }
        options.mode = mode
        replan()
    }

    func setImportPossibleDuplicates(_ value: Bool) {
        guard value != options.importPossibleDuplicates else { return }
        options.importPossibleDuplicates = value
        replan()
    }

    func setAccountTarget(_ target: ImportAccountMappingTarget, forFileAccount fileAccountId: UUID) {
        options.accountMappingOverrides[fileAccountId] = target
        replan()
    }

    func setFallbackAccount(_ accountId: UUID) {
        guard accountId != options.fallbackAccountId else { return }
        options.fallbackAccountId = accountId
        replan()
    }

    private func replan() {
        guard phase == .preview, let file, let appSnapshot else { return }
        planGeneration += 1
        let generation = planGeneration
        let currentOptions = options
        isPlanning = true
        planTask?.cancel()
        planTask = Task { [weak self] in
            do {
                let plan = try await Self.makePlan(file: file, app: appSnapshot, options: currentOptions)
                guard let self, generation == self.planGeneration, !Task.isCancelled else { return }
                self.plan = plan
                self.isPlanning = false
            } catch {
                guard let self, generation == self.planGeneration, !Task.isCancelled else { return }
                self.isPlanning = false
                self.phase = .failed(ImportFailure.from(error))
            }
        }
    }

    // MARK: Applicazione (non annullabile, UI bloccata)

    func apply() async {
        guard canApply, let plan else { return }
        phase = .applying
        do {
            let result = try await applier.apply(
                plan: plan,
                userEmail: userEmail(),
                currencyCode: currencyCode()
            )
            bannerResult = result
            resetPreview()
            isPreviewPresented = false
        } catch {
            Logger.persistence.info("ImportFlow: applicazione fallita (\(ImportFailure.from(error).code, privacy: .public))")
            phase = .failed(ImportFailure.from(error))
        }
        await refreshAndWait()
    }

    func dismissBanner() {
        bannerResult = nil
    }

    // MARK: Annulla (casi 25, 26)

    func prepareUndo() async {
        guard !isBusy else { return }
        sectionMessage = nil
        sectionFailure = nil
        do {
            if let preview = try await applier.inspectUndo() {
                undoPreview = preview
            } else {
                sectionFailure = ImportFailure.from(ImportApplyError.noUndoAvailable)
                await refreshAndWait()
            }
        } catch {
            sectionFailure = ImportFailure.from(error)
        }
    }

    func cancelUndo() {
        undoPreview = nil
    }

    func confirmUndo() async {
        // Non si richiede `undoPreview`: chiudendo l'alert SwiftUI lo azzera prima dell'azione del pulsante.
        guard !isBusy else { return }
        undoPreview = nil
        bannerResult = nil
        phase = .undoing
        do {
            _ = try await applier.undoLastImport(userEmail: userEmail(), currencyCode: currencyCode())
            sectionMessage = L("Importazione annullata.")
        } catch {
            Logger.persistence.info("ImportFlow: annullamento fallito (\(ImportFailure.from(error).code, privacy: .public))")
            sectionFailure = ImportFailure.from(error)
        }
        phase = .idle
        await refreshAndWait()
    }

    /// Testo della conferma di Annulla con gli avvisi obbligatori (collaudo S-71c, casi 25–26).
    static func undoConfirmationMessage(for preview: ImportUndoPreview) -> String {
        let date = preview.journal.appliedAt.formatted(date: .abbreviated, time: .shortened)
        var parts: [String] = []
        switch preview.journal.mode {
        case .add:
            parts.append(String(format: L("Verranno eliminati i dati aggiunti con l'importazione del %@."), date))
            if preview.modifiedImportedTransactionsCount > 0 {
                parts.append(String.localizedStringWithFormat(
                    L("%lld movimenti importati sono stati modificati: verranno eliminati comunque."),
                    preview.modifiedImportedTransactionsCount
                ))
            }
            if preview.removedSplitsCount > 0 {
                parts.append(String(format: L("Spese divise che verranno rimosse: %lld."), preview.removedSplitsCount))
            }
            if preview.removedSplitPaymentsCount > 0 {
                parts.append(String(
                    format: L("Incassi delle spese divise che verranno rimossi: %lld."),
                    preview.removedSplitPaymentsCount
                ))
            }
            parts.append(L("I movimenti creati dopo su un conto importato resteranno senza conto."))
        case .replace:
            parts.append(String(format: L("I dati torneranno com'erano prima dell'importazione del %@."), date))
            parts.append(L("Tutto ciò che hai creato o modificato dopo l'importazione andrà perso. Prima facciamo una copia di sicurezza automatica."))
        }
        return parts.joined(separator: "\n\n")
    }

    /// Testo della seconda conferma di «Sostituisci tutto» (§6.2).
    static func replaceConfirmationMessage(for plan: ImportPlan) -> String {
        String(format: L("Elementi che verranno eliminati: %lld. Prima facciamo una copia di sicurezza."), plan.totalToDelete)
            + "\n\n" + L("La sostituzione vale anche sul cloud e sugli altri dispositivi.")
    }

    /// Testo del banner di esito (§6.3).
    static func bannerText(for result: ImportApplyResult) -> String {
        guard result.counts.hasAnyChanges else {
            return L("Niente da importare: era già tutto presente.")
        }
        let movements = result.counts.created.transactions + result.counts.updated.transactions
        return String.localizedStringWithFormat(L("Importati %lld movimenti"), movements)
    }

    /// Dati salvati ma diario non scritto: l'utente deve sapere che non potrà annullare (parità Android S-71s2).
    static func noUndoWarning(for result: ImportApplyResult) -> String? {
        guard result.journal == nil, result.counts.hasAnyChanges else { return nil }
        return L("Importazione fatta, ma non è stato possibile salvare i dati per annullarla: questa importazione non si può annullare.")
    }

    /// Riga di «Dettagli» dei non validi, tradotta (es. «Movimento #3 · importo non valido»): niente dati personali.
    static func invalidRowText(_ row: ImportInvalidRow) -> String {
        let entity: String
        switch row.entity {
        case .account: entity = L("Conto")
        case .category: entity = L("Categoria")
        case .transaction: entity = L("Movimento")
        case .recurringRule: entity = L("Ricorrenza")
        case .budget: entity = L("Budget")
        case .goal: entity = L("Obiettivo")
        case .split: entity = L("Spesa divisa")
        case .splitPayment: entity = L("Incasso")
        }
        let reason: String
        switch row.reason {
        case .invalidId: reason = L("id non valido")
        case .duplicateIdInFile: reason = L("id ripetuto nel file")
        case .missingName: reason = L("nome mancante")
        case .invalidAmount: reason = L("importo non valido")
        case .invalidDate: reason = L("data non valida")
        case .invalidType: reason = L("tipo non valido")
        case .invalidAccountType: reason = L("tipo di conto non valido")
        case .invalidFrequency: reason = L("frequenza non valida")
        case .invalidMonthOrYear: reason = L("mese o anno non validi")
        case .invalidFields: reason = L("campi non validi")
        }
        return "\(entity) #\((row.index + 1).formatted()) · \(reason)"
    }

    /// Testo di un avviso dell'anteprima.
    static func warningText(_ warning: ImportWarning) -> String {
        switch warning {
        case .legacyFormatIncomplete:
            return L("File di una versione precedente: ricorrenze, colori dei conti e collegamenti dei trasferimenti potrebbero non essere completi.")
        case .unknownFutureFeaturesPresent:
            return L("Alcuni dati di funzioni più nuove non verranno importati.")
        case .attachmentsNotIncluded:
            return L("Gli allegati non sono nel file.")
        case let .differentAccount(fileEmail, _):
            return String(format: L("Il file viene da un altro account (%@)."), maskedEmail(fileEmail))
        case let .differentCurrency(fileCurrency, currentCurrency):
            return String(format: L("File in %@, l'app usa %@: nessuna conversione."), fileCurrency, currentCurrency)
        case let .ambiguousAccountName(name):
            return String(format: L("Più conti si chiamano «%@»: i movimenti vanno al primo."), name)
        case let .orphanTransferLeg(_, name):
            return String(format: L("Trasferimento «%@» incompleto: importato come movimento singolo."), name)
        case let .splitsSkipped(count):
            return String(format: L("Spese divise non importate: %lld. La spesa non c'è, è già divisa o è collegata a un'altra spesa."), count)
        case let .splitPaymentsSkipped(count):
            return String(format: L("Incassi non importati: %lld. Manca la spesa divisa o il movimento del rimborso."), count)
        case let .splitsWillBeRemoved(count):
            return String(format: L("Spese divise che verranno rimosse: %lld. Non sono nel file."), count)
        }
    }

    /// «mario@x.it» → «m…@…»: nessun dato personale completo a schermo.
    nonisolated static func maskedEmail(_ email: String) -> String {
        guard let first = email.first, email.contains("@") else { return "…" }
        return "\(first)…@…"
    }
}
