import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

/// S-88 fase 2: import delle spese divise (lettura, piano Aggiungi/Sostituisci, cascata I-S1, Annulla,
/// incassi immutabili, diari vecchi). Le fixture `backup-v2-splits*.json` sono identiche su Android.
@Suite("Import spese divise (S-88)", .serialized) @MainActor
struct ImportSplitsS88Tests {

    // MARK: - Ambiente

    @MainActor
    private final class NoopSync: ImportSyncCoordinating {
        var isSyncInProgress: Bool { false }
        func checkEligibility() throws {}
        func pauseSync() throws {}
        func resumeSync() {}
        func notifyLocalImportApplied(
            dirtyTransactionIds: Set<UUID>, deletedAccountIds: Set<UUID>, createdAccountIds: Set<UUID>, hasChanges: Bool
        ) {}
    }

    private struct Env {
        let container: ModelContainer
        let applier: ImportApplier
        let dir: URL
    }

    private func makeEnv(schema: Schema = Schema(versionedSchema: SchemaV4.self)) throws -> Env {
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let dir = FileManager.default.temporaryDirectory.appending(path: "s88-\(UUID().uuidString)", directoryHint: .isDirectory)
        let storage = ImportBackupStorage(baseDirectory: dir, diskSpaceProvider: { _ in nil })
        return Env(container: container, applier: ImportApplier(modelContainer: container, storage: storage, syncCoordinator: NoopSync()), dir: dir)
    }

    private func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/import/\(name)"))
    }

    private func read(_ name: String) throws -> ImportFile {
        try ImportReader.read(data: try fixture(name), timeZone: TimeZone(identifier: "UTC")!)
    }

    private static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private static let now = ISO8601DateFormatter().date(from: "2026-11-30T12:00:00Z")!

    @discardableResult
    private func importFile(
        _ file: ImportFile, into env: Env, mode: ImportMode, resolution: ImportConflictResolution = .keepApp
    ) async throws -> ImportApplyResult {
        let app = try await env.applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try ImportPlanner.plan(
            file: file, app: app, options: ImportOptions(mode: mode, conflictResolution: resolution), calendar: Self.utc
        )
        return try await env.applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR", now: Self.now)
    }

    private func state(_ env: Env) async throws -> ImportAppSnapshot {
        try await env.applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
    }

    private static func uuid(_ s: String) -> UUID { UUID(uuidString: s)! }
    private static let e1 = uuid("E0000000-0000-4000-8000-000000000001")
    private static let e2 = uuid("E0000000-0000-4000-8000-000000000002")
    private static let s1 = uuid("5A000000-0000-4000-8000-000000000001")
    private static let s2 = uuid("5A000000-0000-4000-8000-000000000002")
    private static let s4 = uuid("5A000000-0000-4000-8000-000000000004")
    private static let c1 = uuid("CA000000-0000-4000-8000-000000000001")

    private static func txSnapshots(_ app: ImportAppSnapshot) -> [SplitTxSnapshot] {
        app.transactions.map {
            SplitTxSnapshot(id: $0.id, amount: $0.amount, type: $0.type, date: $0.date, isDone: $0.isDone,
                            isTransfer: $0.isTransfer, templateId: $0.templateId,
                            recurringFrequency: $0.recurringFrequency, accountId: $0.accountId)
        }
    }

    private static func index(_ app: ImportAppSnapshot) -> SplitIndex {
        SplitIndex.build(splits: app.splits, payments: app.splitPayments, transactions: txSnapshots(app))
    }

    /// I-S1: ogni split punta a un movimento esistente; ogni incasso a uno split esistente; ogni «money» a un movimento.
    private static func assertCoherent(_ app: ImportAppSnapshot) {
        let txIds = Set(app.transactions.map(\.id))
        let splitIds = Set(app.splits.map(\.id))
        #expect(app.splits.allSatisfy { txIds.contains($0.expenseTransactionId) })
        #expect(app.splitPayments.allSatisfy { splitIds.contains($0.splitId) })
        #expect(app.splitPayments.allSatisfy { $0.kind != SplitLimits.paymentKindMoney || $0.transactionId.map(txIds.contains) == true })
    }

    // MARK: - Lettura

    @Test("Lettore: chiavi note, decimali esatti, participantsJSON rotto conservato, partecipanti via codec")
    func readerParsesSplits() throws {
        let file = try read("backup-v2-splits.json")
        #expect(file.invalidRows.isEmpty)
        #expect(!file.warnings.contains { if case .unknownFutureFeaturesPresent = $0 { return true }; return false })
        #expect(file.splits.count == 4)
        #expect(file.splitPayments.count == 3)
        #expect(file.splits.first { $0.id == Self.s4 }?.participantsJSON == "{rotto")
        let custom = try #require(file.splits.first { $0.id == Self.s2 })
        #expect(custom.mode == SplitLimits.modeCustom)
        let luca = try #require(SplitParticipantCodec.decode(custom.participantsJSON)?.first)
        #expect(luca.owed == Decimal(string: "25"))
        #expect(luca.settledAt == ISO8601DateFormatter().date(from: "2026-11-20T10:00:00Z"))
        #expect(custom.participantsJSON == SplitParticipantCodec.encode(SplitParticipantCodec.decode(custom.participantsJSON)!))
        #expect(file.splits.first { $0.archivedAt != nil }?.id == Self.uuid("5A000000-0000-4000-8000-000000000003"))
        #expect(file.splitPayments.first { $0.id == Self.c1 }?.amount == Decimal(string: "33.33"))
        #expect(file.splitPayments.contains { $0.participantId == nil && $0.amount == Decimal(string: "0.01") })
    }

    @Test("Lettore: righe non valide e id ripetuti scartati, il resto si importa")
    func readerOrphansAndInvalidRows() throws {
        let file = try read("backup-v2-splits-orphans.json")
        #expect(file.splits.map(\.id) == [Self.s1, Self.uuid("5A000000-0000-4000-8000-000000000005")])
        #expect(file.splitPayments.count == 4)
        let invalid = Set(file.invalidRows)
        #expect(invalid.contains(ImportInvalidRow(entity: .split, index: 2, reason: .invalidFields)))
        #expect(invalid.contains(ImportInvalidRow(entity: .split, index: 3, reason: .duplicateIdInFile)))
        #expect(invalid.contains(ImportInvalidRow(entity: .splitPayment, index: 3, reason: .invalidFields)))
        #expect(invalid.contains(ImportInvalidRow(entity: .splitPayment, index: 4, reason: .duplicateIdInFile)))
        #expect(file.invalidRows.count == 4)
    }

    @Test("Lettore: splits non array → file malformato")
    func readerRejectsMalformedSplits() {
        let json = #"{"formatVersion":2,"exportedAt":"2026-11-30T10:00:00Z","transactions":[],"splits":{}}"#
        #expect(throws: ImportReadError.malformedJSON) { try ImportReader.read(data: Data(json.utf8)) }
    }

    // MARK: - Piano

    @Test("Aggiungi su app vuota: orfani saltati con avviso, il resto entra")
    func addSkipsOrphans() throws {
        let plan = try ImportPlanner.plan(file: try read("backup-v2-splits-orphans.json"), app: ImportAppSnapshot(),
                                          options: ImportOptions(mode: .add), calendar: Self.utc)
        #expect(plan.splitsToCreate.map(\.id) == [Self.s1])
        #expect(plan.splitPaymentsToCreate.map(\.id) == [Self.c1])
        #expect(plan.warnings.contains(.splitsSkipped(count: 1)))
        #expect(plan.warnings.contains(.splitPaymentsSkipped(count: 3)))
        Self.assertCoherent(ImportPlanner.applying(plan, to: ImportAppSnapshot()))
    }

    @Test("Aggiungi: conflitti, doppioni sulla stessa spesa, spostamenti e incassi immutabili")
    func addConflictRules() throws {
        let file = try read("backup-v2-splits.json")
        let empty = ImportPlanner.applying(
            try ImportPlanner.plan(file: file, app: ImportAppSnapshot(), options: ImportOptions(mode: .add), calendar: Self.utc),
            to: ImportAppSnapshot()
        )
        let s1 = try #require(empty.splits.first { $0.id == Self.s1 })
        let otherParticipants = SplitParticipantCodec.encode([SplitParticipantSnapshot(id: UUID(), name: "Zoe", order: 0)])
        let changedS1 = SplitSnapshot(id: s1.id, expenseTransactionId: s1.expenseTransactionId, mode: s1.mode,
                                      includeMe: false, participantsJSON: otherParticipants, createdAt: s1.createdAt)
        let c1 = try #require(empty.splitPayments.first { $0.id == Self.c1 })
        let changedC1 = SplitPaymentSnapshot(id: c1.id, splitId: c1.splitId, participantId: c1.participantId, kind: c1.kind,
                                             amount: 99, transactionId: c1.transactionId, date: c1.date, createdAt: c1.createdAt)
        let app = ImportAppSnapshot(
            accounts: empty.accounts, categories: empty.categories, transactions: empty.transactions,
            splits: empty.splits.map { $0.id == Self.s1 ? changedS1 : $0 },
            splitPayments: empty.splitPayments.map { $0.id == Self.c1 ? changedC1 : $0 }
        )

        let keep = try ImportPlanner.plan(file: file, app: app, options: ImportOptions(mode: .add), calendar: Self.utc)
        #expect(keep.splitsToUpdate.isEmpty && keep.splitsToCreate.isEmpty && keep.splitPaymentsToCreate.isEmpty)
        #expect(keep.conflictsKeptApp.splits == 1)

        let use = try ImportPlanner.plan(file: file, app: app,
                                         options: ImportOptions(mode: .add, conflictResolution: .useFile), calendar: Self.utc)
        let updated = try #require(use.splitsToUpdate.first)
        #expect(use.splitsToUpdate.count == 1)
        #expect(updated.includeMe == true && updated.participantsJSON == s1.participantsJSON)
        #expect(updated.expenseTransactionId == s1.expenseTransactionId && updated.createdAt == s1.createdAt)
        #expect(use.splitPaymentsToCreate.isEmpty && use.splitPaymentsToDelete.isEmpty) // I-S4
        #expect(ImportPlanner.applying(use, to: app).splitPayments.first { $0.id == Self.c1 }?.amount == 99)

        // Lo split del file punta a un'altra spesa → mai spostato.
        let moved = ImportAppSnapshot(transactions: empty.transactions,
                                      splits: [SplitSnapshot(id: Self.s1, expenseTransactionId: Self.e2, participantsJSON: "[]")])
        let movedPlan = try ImportPlanner.plan(file: file, app: moved,
                                               options: ImportOptions(mode: .add, conflictResolution: .useFile), calendar: Self.utc)
        #expect(!movedPlan.splitsToUpdate.contains { $0.id == Self.s1 })
        #expect(!movedPlan.splitPaymentsToCreate.contains { $0.splitId == Self.s1 })
        #expect(movedPlan.warnings.contains { if case .splitsSkipped = $0 { return true }; return false })

        // Spesa già divisa nell'app con un altro split → niente doppione.
        let other = ImportAppSnapshot(transactions: empty.transactions,
                                      splits: [SplitSnapshot(id: UUID(), expenseTransactionId: Self.e1, participantsJSON: "[]")])
        let dupPlan = try ImportPlanner.plan(file: file, app: other, options: ImportOptions(mode: .add), calendar: Self.utc)
        #expect(!dupPlan.splitsToCreate.contains { $0.expenseTransactionId == Self.e1 })
        #expect(dupPlan.splitsToCreate.count == 3)
    }

    @Test("Sostituisci: file senza spese divise le rimuove tutte e lo dice; con spese divise lo stato è il file")
    func replaceUsesFileAsTruth() throws {
        let file = try read("backup-v2-splits.json")
        let withSplits = ImportPlanner.applying(
            try ImportPlanner.plan(file: file, app: ImportAppSnapshot(), options: ImportOptions(mode: .add), calendar: Self.utc),
            to: ImportAppSnapshot()
        )
        let noSplits = try ImportPlanner.plan(file: try read("backup-v2-full.json"), app: withSplits,
                                              options: ImportOptions(mode: .replace), calendar: Self.utc)
        #expect(Set(noSplits.splitsToDelete) == Set(withSplits.splits.map(\.id)))
        #expect(Set(noSplits.splitPaymentsToDelete) == Set(withSplits.splitPayments.map(\.id)))
        #expect(noSplits.warnings.contains(.splitsWillBeRemoved(count: 4)))
        Self.assertCoherent(ImportPlanner.applying(noSplits, to: withSplits))

        // Stato con uno split e un incasso in più e uno split modificato → torna esattamente il file.
        let extraSplit = SplitSnapshot(id: UUID(), expenseTransactionId: Self.e2, participantsJSON: "[]")
        let extraPayment = SplitPaymentSnapshot(id: UUID(), splitId: Self.s1, kind: SplitLimits.paymentKindOffset, amount: 1,
                                                date: Self.now)
        let drifted = ImportAppSnapshot(
            accounts: withSplits.accounts, categories: withSplits.categories, transactions: withSplits.transactions,
            splits: withSplits.splits.map {
                $0.id == Self.s1 ? SplitSnapshot(id: $0.id, expenseTransactionId: $0.expenseTransactionId, includeMe: false,
                                                  participantsJSON: $0.participantsJSON, createdAt: $0.createdAt) : $0
            } + [extraSplit],
            splitPayments: withSplits.splitPayments + [extraPayment]
        )
        let plan = try ImportPlanner.plan(file: file, app: drifted, options: ImportOptions(mode: .replace), calendar: Self.utc)
        let result = ImportPlanner.applying(plan, to: drifted)
        #expect(Set(result.splits) == Set(file.splits))
        #expect(Set(result.splitPayments) == Set(file.splitPayments))
        #expect(plan.warnings.contains(.splitsWillBeRemoved(count: 1)))
    }

    @Test("Cascata I-S1: Sostituisci toglie le divisioni delle spese cancellate; gli orfani di sync restano in Aggiungi")
    func cascadeOnlyForThisOperation() throws {
        let tx = ImportTransactionSnapshot(id: UUID(), name: "Vecchia", amount: 10, type: "Uscita", date: Self.now, createdAt: Self.now)
        let split = SplitSnapshot(id: UUID(), expenseTransactionId: tx.id, participantsJSON: "[]")
        let payment = SplitPaymentSnapshot(id: UUID(), splitId: split.id, kind: SplitLimits.paymentKindOffset, amount: 1, date: Self.now)
        let waiting = SplitSnapshot(id: UUID(), expenseTransactionId: UUID(), participantsJSON: "[]") // spesa non ancora arrivata
        let app = ImportAppSnapshot(transactions: [tx], splits: [split, waiting], splitPayments: [payment])

        let add = try ImportPlanner.plan(file: try read("backup-v2-splits.json"), app: app,
                                         options: ImportOptions(mode: .add), calendar: Self.utc)
        #expect(add.splitsToDelete.isEmpty && add.splitPaymentsToDelete.isEmpty)

        let cascade = ImportPlanner.cascadeDeletions(splits: app.splits, payments: app.splitPayments,
                                                     deletedTransactionIds: [tx.id], deletedSplitIds: [])
        #expect(cascade.splitIds == [split.id])
        #expect(cascade.paymentIds == [payment.id])
    }

    @Test("Contenitore senza spese divise: avviso, nessuna divisione, nessun crash (D6)")
    func olderSchemaSkipsSplits() async throws {
        let env = try makeEnv(schema: Schema(versionedSchema: SchemaV3.self))
        defer { try? FileManager.default.removeItem(at: env.dir) }
        let file = try read("backup-v2-splits.json")
        let app = try await state(env)
        #expect(!app.supportsSplits)
        let plan = try ImportPlanner.plan(file: file, app: app, options: ImportOptions(mode: .add), calendar: Self.utc)
        #expect(plan.warnings.contains(.unknownFutureFeaturesPresent(keys: ["splitPayments", "splits"])))
        #expect(plan.splitsToCreate.isEmpty && plan.splitPaymentsToCreate.isEmpty)
        let result = try await env.applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR", now: Self.now)
        #expect(result.counts.created.transactions == 6)
    }

    // MARK: - Archivio reale (SwiftData in memoria)

    @Test("Round-trip I-S3/I-S6: import in app vuota → stessi split e incassi, stesso SplitIndex, export = fixture")
    func roundTripIntoEmptyStore() async throws {
        let env = try makeEnv()
        defer { try? FileManager.default.removeItem(at: env.dir) }
        let data = try fixture("backup-v2-splits.json")
        let file = try ImportReader.read(data: data)
        let result = try await importFile(file, into: env, mode: .replace)
        #expect(result.counts.created.splits == 4 && result.counts.created.splitPayments == 3)

        let app = try await state(env)
        Self.assertCoherent(app)
        #expect(Set(app.splits) == Set(file.splits))
        #expect(Set(app.splitPayments) == Set(file.splitPayments))
        #expect(app.splits.first { $0.id == Self.s4 }?.participantsJSON == "{rotto")
        let fromStore = Self.index(app)
        let fromFile = SplitIndex.build(splits: file.splits, payments: file.splitPayments, transactions: Self.txSnapshots(app))
        #expect(fromStore.resultsBySplitId == fromFile.resultsBySplitId)
        let open = try #require(fromStore.result(for: Self.s1))
        #expect(open.isValid && open.status == .open)
        #expect(fromStore.result(for: Self.s2)?.status == .settled)
        #expect(fromStore.result(for: Self.uuid("5A000000-0000-4000-8000-000000000003"))?.status == .archived)

        // Il backup prodotto dall'app ha le stesse spese divise della fixture (che Android produce e legge uguale).
        let exported = try BackupExport.encodeData(BackupExport(snapshot: app, exportedAt: Self.now))
        let mine = try #require(try JSONSerialization.jsonObject(with: exported) as? NSDictionary)
        let source = try #require(try JSONSerialization.jsonObject(with: data) as? NSDictionary)
        #expect((mine["splits"] as? NSArray) == (source["splits"] as? NSArray))
        #expect((mine["splitPayments"] as? NSArray) == (source["splitPayments"] as? NSArray))

        // Reimportare il proprio export non cambia nulla.
        let again = try ImportPlanner.plan(file: try ImportReader.read(data: exported), app: app,
                                           options: ImportOptions(mode: .add), calendar: Self.utc)
        #expect(!again.hasAnyChanges)
    }

    @Test("Annulla Aggiungi (I-S5): via le divisioni importate e gli incassi aggiunti dopo; ripristino degli split aggiornati")
    func undoAddRestoresExactly() async throws {
        let env = try makeEnv()
        defer { try? FileManager.default.removeItem(at: env.dir) }
        let file = try read("backup-v2-splits.json")
        // Stato iniziale: solo la spesa E1 con uno split S1 diverso (verrà aggiornato con «usa il file»).
        let seed = ImportFile(
            format: .backupV2, formatVersion: 2, platform: nil, exportedAt: nil, userEmail: nil, currencyCode: "EUR",
            accounts: file.accounts, categories: [], transactions: file.transactions.filter { $0.id == Self.e1 },
            recurringRules: [], budgets: [], goals: [], invalidRows: [], warnings: [],
            splits: file.splits.filter { $0.id == Self.s1 }.map {
                SplitSnapshot(id: $0.id, expenseTransactionId: $0.expenseTransactionId, includeMe: false,
                              participantsJSON: $0.participantsJSON, createdAt: $0.createdAt)
            }
        )
        try await importFile(seed, into: env, mode: .replace)
        let before = try await state(env)

        let result = try await importFile(file, into: env, mode: .add, resolution: .useFile)
        #expect(result.counts.updated.splits == 1 && result.counts.created.splits == 3)
        #expect(result.journal?.previousSplits?.count == 1)

        // Dopo l'import l'utente registra un incasso sullo split importato S2.
        let context = ModelContext(env.container)
        context.insert(SplitPayment(splitId: Self.s2, kind: SplitLimits.paymentKindOffset, amount: 5))
        try context.save()

        let preview = try #require(try await env.applier.inspectUndo(now: Self.now))
        #expect(preview.removedSplitsCount == 3)
        _ = try await env.applier.undoLastImport(now: Self.now)
        let after = try await state(env)
        Self.assertCoherent(after)
        #expect(Set(after.splits) == Set(before.splits))
        #expect(Set(after.splitPayments) == Set(before.splitPayments))
        #expect(Set(after.transactions.map(\.id)) == Set(before.transactions.map(\.id)))
    }

    @Test("Annulla Sostituisci (I-S5) e incassi immutabili (I-S4)")
    func undoReplaceAndImmutablePayments() async throws {
        let env = try makeEnv()
        defer { try? FileManager.default.removeItem(at: env.dir) }
        try await importFile(try read("backup-v2-splits.json"), into: env, mode: .replace)
        let before = try await state(env)

        // Un file con lo stesso incasso C1 ma importo diverso non lo modifica, né in Aggiungi né in Sostituisci.
        let changed = try read("backup-v2-splits.json")
        var tampered = changed
        tampered.splitPayments = changed.splitPayments.map {
            $0.id == Self.c1 ? SplitPaymentSnapshot(id: $0.id, splitId: $0.splitId, participantId: $0.participantId, kind: $0.kind,
                                                    amount: 99, transactionId: $0.transactionId, date: $0.date,
                                                    createdAt: $0.createdAt) : $0
        }
        try await importFile(tampered, into: env, mode: .add, resolution: .useFile)
        try await importFile(tampered, into: env, mode: .replace)
        #expect(try await state(env).splitPayments.first { $0.id == Self.c1 }?.amount == Decimal(string: "33.33"))

        // Sostituisci con un backup senza spese divise → rimosse; Annulla → tornano esattamente.
        let result = try await importFile(try read("backup-v2-full.json"), into: env, mode: .replace)
        #expect(result.counts.deleted.splits == 4 && result.counts.deleted.splitPayments == 3)
        let emptied = try await state(env)
        #expect(emptied.splits.isEmpty && emptied.splitPayments.isEmpty)
        _ = try await env.applier.undoLastImport(now: Self.now)
        let restored = try await state(env)
        Self.assertCoherent(restored)
        #expect(Set(restored.splits) == Set(before.splits))
        #expect(Set(restored.splitPayments) == Set(before.splitPayments))
    }

    // MARK: - Diario

    @Test("Diario scritto prima di S-88 (senza campi split) si legge ancora")
    func oldJournalDecodes() throws {
        let journal = ImportJournal(
            version: 1, id: UUID(), mode: .add, appliedAt: Self.now, expiresAt: Self.now, backupFileName: "backup-1-a.json",
            counts: .zero, createdAccountIds: [], createdCategoryIds: [], createdTransactionIds: [Self.e1],
            createdRecurringRuleIds: [], createdBudgetIds: [], createdGoalIds: [], previousAccounts: [], previousCategories: [],
            previousTransactions: [], previousRecurringRules: [], previousBudgets: [], previousGoals: [], importedTransactions: []
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        var object = try #require(try JSONSerialization.jsonObject(with: try encoder.encode(journal)) as? [String: Any])
        object.removeValue(forKey: "createdSplitIds")
        object.removeValue(forKey: "createdSplitPaymentIds")
        object.removeValue(forKey: "previousSplits")
        var counts = try #require(object["counts"] as? [String: [String: Int]])
        for key in counts.keys { counts[key]?.removeValue(forKey: "splits"); counts[key]?.removeValue(forKey: "splitPayments") }
        object["counts"] = counts
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let old = try decoder.decode(ImportJournal.self, from: try JSONSerialization.data(withJSONObject: object))
        #expect(old.createdSplitIds == nil && old.previousSplits == nil)
        #expect(old.counts == .zero)
        #expect(old.createdTransactionIds == [Self.e1])
    }
}
