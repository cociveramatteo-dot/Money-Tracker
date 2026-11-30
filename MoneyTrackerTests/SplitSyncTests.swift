import CryptoKit
import Foundation
import Supabase
import SwiftData
import Testing
@testable import MoneyTracker

/// S-80e: sync iOS delle spese divise (progetto §3.3, §10, casi 33–42, 47–48; A15; I8).
@Suite(.serialized)
@MainActor
struct SplitSyncTests {

    // MARK: - Due dispositivi

    @Test(arguments: [false, true])
    func parallelPaymentsFromTwoDevicesAreBothKept(encrypted: Bool) async throws {
        let server = try Server(encrypted: encrypted)
        defer { server.cleanup() }
        let a = try server.device(), b = try server.device()
        let (_, split) = try a.insertSplit()
        try await a.push()
        try await b.pull()
        #expect(try b.splits().map(\.id) == [split.id])

        // Caso 34: due incassi registrati offline sui due telefoni.
        let p1 = try a.insertPayment(splitId: split.id, amount: 10)
        let p2 = try b.insertPayment(splitId: split.id, amount: 15)
        try await a.push()
        try await b.push()
        try await a.pull()
        try await b.pull()

        #expect(try await server.ids(.splitPayments) == [p1.id, p2.id])
        #expect(Set(try a.payments().map(\.id)) == [p1.id, p2.id])
        #expect(Set(try b.payments().map(\.id)) == [p1.id, p2.id])
        // I8: un incasso conta una volta sola per id.
        #expect(try b.payments().count == 2)
    }

    /// S-80s: gli incassi non cambiano mai dopo la creazione: ogni sync manda solo quelli che mancano al server
    /// (prima venivano rimandati tutti a ogni sync: con 5000 incassi ~1 MB a ogni avvio).
    @Test(arguments: [false, true])
    func paymentsAreUploadedOnlyOnce(encrypted: Bool) async throws {
        let server = try Server(encrypted: encrypted)
        defer { server.cleanup() }
        let a = try server.device(), b = try server.device()
        let (_, split) = try a.insertSplit()
        for amount in [5, 6, 7] as [Decimal] { _ = try a.insertPayment(splitId: split.id, amount: amount) }
        try await a.push()
        #expect(server.upsertedRows["split_payment"] == 3)
        #expect(try await server.ids(.splitPayments).count == 3)

        try await a.pull()
        try await a.push()
        #expect(server.upsertedRows["split_payment"] == 3, "nessun incasso rimandato")

        // Primo scambio di un altro telefono con un incasso solo suo (base assente): parte solo quello.
        let offline = try b.insertPayment(splitId: split.id, amount: 9)
        try await b.push()
        #expect(server.upsertedRows["split_payment"] == 4)
        try await b.pull()
        try await a.pull()
        #expect(Set(try a.payments().map(\.id)).contains(offline.id))
        #expect(try await server.ids(.splitPayments).count == 4)

        // Gli split (modificabili: saldato, archiviato, persone) restano inviati per intero.
        let before = server.upsertedRows["split"] ?? 0
        try await a.push()
        #expect((server.upsertedRows["split"] ?? 0) > before)
    }

    @Test(arguments: [false, true])
    func crossDeletionRemovesSplitAndKeepsOfflinePaymentAsOrphan(encrypted: Bool) async throws {
        let server = try Server(encrypted: encrypted)
        defer { server.cleanup() }
        let a = try server.device(), b = try server.device()
        let (expense, split) = try a.insertSplit()
        let p1 = try a.insertPayment(splitId: split.id, amount: 10)
        try await a.push()
        try await b.pull()

        // Caso 36: A elimina spesa, split e incasso; B registra un incasso offline.
        for model in try a.payments() { a.context.delete(model) }
        for model in try a.splits() { a.context.delete(model) }
        if let local = try a.context.fetch(FetchDescriptor<Transaction>()).first(where: { $0.id == expense.id }) {
            a.context.delete(local)
        }
        try a.context.save()
        let p3 = try b.insertPayment(splitId: split.id, amount: 5)
        try await a.push()
        try await b.push()
        try await b.pull()
        try await a.pull()

        #expect(try await server.ids(.splits).isEmpty)
        #expect(try await server.ids(.splitPayments) == [p3.id])
        #expect(try b.splits().isEmpty)
        #expect(try b.payments().map(\.id) == [p3.id])
        #expect(try a.payments().map(\.id) == [p3.id])
        #expect(!(try b.payments().map(\.id)).contains(p1.id))
        // I9: l'incasso orfano non rompe la sync successiva.
        try await b.push()
        try await b.pull()
        #expect(try b.payments().map(\.id) == [p3.id])
    }

    @Test(arguments: [false, true])
    func remoteEditWinsWholeRowAndRawJSONIsNeverReencoded(encrypted: Bool) async throws {
        let server = try Server(encrypted: encrypted)
        defer { server.cleanup() }
        let a = try server.device()
        let split = Split(expenseTransactionId: UUID(), mode: SplitLimits.modeCustom, includeMe: false,
                          rawParticipantsJSON: #"[{"id":"0B7E5B0C-1A2B-4C3D-8E9F-001122334455","name":"Marco","order":0,"owed":"26.60"}]"#,
                          archivedAt: Date(timeIntervalSince1970: 1_800_000_000),
                          createdAt: Date(timeIntervalSince1970: 1_790_000_000))
        try await server.seed([SBSplit(split, userId: server.user)], table: .splits)

        // Caso 37: lo split arriva prima della sua spesa (orfano), idratato col testo originale.
        try await a.pull()
        let local = try #require(try a.splits().first)
        #expect(local.participantsJSON == split.participantsJSON)
        #expect(local.archivedAt == split.archivedAt)
        #expect(local.includeMe == false)

        // Ripristino da un altro telefono: archivedAt torna nil (NULL esplicito, riga intera).
        let restored = Split(id: split.id, expenseTransactionId: split.expenseTransactionId,
                             mode: SplitLimits.modeCustom, includeMe: false,
                             rawParticipantsJSON: split.participantsJSON, archivedAt: nil,
                             createdAt: split.createdAt)
        try await server.seed([SBSplit(restored, userId: server.user)], table: .splits)
        try await a.pull()
        #expect(try a.splits().first?.archivedAt == nil)

        try await a.push()
        let rows: [SBSplit] = try await server.select(.splits)
        #expect(rows.map(\.participants) == [split.participantsJSON])
        #expect(rows.first?.archivedAt == nil)
    }

    /// Collaudo S-80e, casi 35 e 33: due telefoni cambiano le persone in parallelo.
    /// Vince l'ultimo che sincronizza (riga intera); gli incassi restano (tabella propria).
    @Test(arguments: [false, true])
    func parallelSplitEditsLastWinsAndPaymentsSurvive(encrypted: Bool) async throws {
        let server = try Server(encrypted: encrypted)
        defer { server.cleanup() }
        let a = try server.device(), b = try server.device()
        let (_, split) = try a.insertSplit(name: "Marco")
        let payment = try a.insertPayment(splitId: split.id, amount: 10)
        try await a.push()
        try await b.pull()

        try #require(try a.splits().first).setParticipants([SplitParticipant(name: "Anna", order: 0)])
        try a.context.save()
        try #require(try b.splits().first).setParticipants([SplitParticipant(name: "Luca", order: 0),
                                                            SplitParticipant(name: "Sara", order: 1)])
        try b.context.save()
        let winner = try #require(try b.splits().first).participantsJSON
        try await a.push()
        try await b.push()
        try await a.pull()
        try await b.pull()

        let rows: [SBSplit] = try await server.select(.splits)
        #expect(rows.map(\.participants) == [winner])
        #expect(try a.splits().map(\.participantsJSON) == [winner])
        #expect(try b.splits().map(\.participantsJSON) == [winner])
        #expect(try a.payments().map(\.id) == [payment.id])
        #expect(try b.payments().map(\.id) == [payment.id])
    }

    /// Collaudo S-80e, caso 42: uno split di una versione futura passa dalla sync senza essere toccato.
    @Test(arguments: [false, true])
    func futureSchemaSplitTravelsUntouched(encrypted: Bool) async throws {
        let server = try Server(encrypted: encrypted)
        defer { server.cleanup() }
        let a = try server.device()
        let json = #"{"v":2,"people":[{"who":"Marco","debt":"12.00"}]}"#
        let future = Split(expenseTransactionId: UUID(), direction: "debt", schemaVersion: 2,
                           mode: "future-mode", rawParticipantsJSON: json,
                           createdAt: Date(timeIntervalSince1970: 1_790_000_000))
        try await server.seed([SBSplit(future, userId: server.user)], table: .splits)

        try await a.pull()
        let local = try #require(try a.splits().first)
        #expect(local.schemaVersion == 2)
        #expect(local.direction == "debt")
        #expect(local.participantsJSON == json)

        try await a.push()
        try await a.pull()
        let rows: [SBSplit] = try await server.select(.splits)
        #expect(rows.count == 1)
        #expect(rows.first?.schemaVersion == 2)
        #expect(rows.first?.direction == "debt")
        #expect(rows.first?.mode == "future-mode")
        #expect(rows.first?.participants == json)
    }

    // MARK: - I8 idempotenza

    @Test(arguments: [false, true])
    func twoConsecutivePullsChangeNothing(encrypted: Bool) async throws {
        let server = try Server(encrypted: encrypted)
        defer { server.cleanup() }
        let a = try server.device(), b = try server.device()
        let (_, split) = try a.insertSplit()
        _ = try a.insertPayment(splitId: split.id, amount: 10)
        _ = try a.insertPayment(splitId: split.id, amount: Self.dec("0.01"), kind: SplitLimits.paymentKindOffset)
        try await a.push()
        try await a.push()

        try await b.pull()
        let first = try E2EVerifier.Snapshot(context: b.context, userId: server.user)
        try await b.pull()
        let second = try E2EVerifier.Snapshot(context: b.context, userId: server.user)
        let receipt = try E2EVerifier.verify(local: first, remote: second)
        #expect(receipt.byKind["split"] != nil)
        #expect(receipt.byKind["split_payment"] != nil)
        #expect(try b.payments().count == 2)
        #expect(try await server.ids(.splitPayments).count == 2)
        #expect(!b.context.hasChanges)
    }

    // MARK: - A15 tabella mancante

    @Test(arguments: [false, true])
    func missingTableIsSkippedAndItsBaseForgotten(encrypted: Bool) async throws {
        let server = try Server(encrypted: encrypted)
        defer { server.cleanup() }
        let a = try server.device()
        let (_, split) = try a.insertSplit()
        try await a.push()
        #expect(a.baseline.tables[SyncTable.splits.kind] == [split.id])

        // Script S-80d tolto: 404 PGRST205 in chiaro, 23514 sul vault.
        server.splitsMissing = true
        let expense = Transaction(name: "Dopo", amount: 3, type: .uscita)
        a.context.insert(expense)
        try a.context.save()
        a.service.markTransactionDirty(expense.id)
        try await a.push()
        try await a.pull()
        #expect(try await server.ids(.transactions).contains(expense.id))
        #expect(try a.splits().map(\.id) == [split.id])
        guard !encrypted else {
            // Vault: only the write was rejected; the push forgot the base, the pull re-read the rows.
            #expect(a.baseline.tables[SyncTable.splits.kind] == [split.id])
            return
        }
        #expect(a.baseline.tables[SyncTable.splits.kind] == nil)
        #expect(a.baseline.tables[SyncTable.splitPayments.kind] == nil)

        // Lo script torna con le tabelle vuote: nessuna cancellazione locale, il locale risale.
        server.splitsMissing = false
        try await server.wipeSplitTables()
        try await a.pull()
        #expect(try a.splits().map(\.id) == [split.id])
        try await a.push()
        #expect(try await server.ids(.splits) == [split.id])
    }

    /// S-80f1: a plain row out of bounds (23514) is a normal sync error: the table is not skipped
    /// and its base survives, so the next sync does not take local rows for new ones.
    @Test func plainCheckViolationFailsTheSyncAndKeepsTheBase() async throws {
        let server = try Server(encrypted: false)
        defer { server.cleanup() }
        let a = try server.device()
        let (_, split) = try a.insertSplit()
        try await a.push()
        #expect(a.baseline.tables[SyncTable.splits.kind] == [split.id])

        let (_, second) = try a.insertSplit(name: "Anna")
        server.plainSplitRowRejected = true
        await #expect(throws: PostgrestError.self) { try await a.push() }
        #expect(a.baseline.tables[SyncTable.splits.kind] == [split.id])
        #expect(try await server.ids(.splits) == [split.id])

        server.plainSplitRowRejected = false
        try await a.push()
        #expect(try await server.ids(.splits) == [split.id, second.id])
        #expect(a.baseline.tables[SyncTable.splits.kind] == [split.id, second.id])
    }

    /// S-80f1: the vault check rejecting the split kind (23514) still skips the table (A15).
    @Test func vaultKindRejectionIsReportedAsUnavailable() async throws {
        let server = try Server(encrypted: true)
        defer { server.cleanup() }
        let a = try server.device()
        let (_, split) = try a.insertSplit()
        server.splitsMissing = true
        do {
            try await server.transport.upsert([SBSplit(split, userId: server.user)], table: .splits, userId: server.user)
            Issue.record("The vault without script S-80d must reject the split kind")
        } catch {
            #expect(SyncTable.isUnavailableSplitTable(error, table: .splits), "\(type(of: error)): \(error)")
        }
        try await a.push()
        #expect(try await server.ids(.splits).isEmpty)
    }

    @Test func unavailableSplitTableErrorsAreRecognised() {
        #expect(SyncTable.isUnavailableSplitTable(PostgrestError(code: "PGRST205", message: "x"), table: .splits))
        #expect(SyncTable.isUnavailableSplitTable(PostgrestError(code: "42P01", message: "x"), table: .splitPayments))
        // S-80f1: 23514 means "unavailable" only when the vault rejects the kind, never on the plain tables.
        #expect(SyncTable.isUnavailableSplitTable(VaultRemote.Failure.splitKindRejected, table: .splits))
        #expect(!SyncTable.isUnavailableSplitTable(PostgrestError(code: "23514", message: "x"), table: .splits))
        #expect(!SyncTable.isUnavailableSplitTable(VaultRemote.Failure.splitKindRejected, table: .transactions))
        #expect(!SyncTable.isUnavailableSplitTable(PostgrestError(code: "PGRST205", message: "x"), table: .transactions))
        #expect(!SyncTable.isUnavailableSplitTable(PostgrestError(code: "P0001", message: "bt_e2e_active"), table: .splits))
        #expect(E2EServer.operationStateChanged(PostgrestError(code: "P0001", message: "bt_e2e_split_pending")))
    }

    @Test func oldSchemaContainerNeverTouchesSplitTables() async throws {
        let server = try Server(encrypted: false)
        defer { server.cleanup() }
        let a = try server.device(schema: Schema(versionedSchema: SchemaV3.self))
        a.context.insert(Account(name: "Conto", type: .conto))
        try a.context.save()
        try await a.push()
        try await a.pull()
        #expect(!server.memory.calls.contains { call in
            switch call {
            case .fetchIds(let table, _), .select(let table, _), .upsert(let table, _, _), .delete(let table, _, _):
                table.isSplitTable
            default: false
            }
        })
    }

    // MARK: - Vault e migratore E2E (caso 48)

    @Test func vaultKeepsSplitsEncryptedThroughEnableAndDisable() async throws {
        let server = try Server(encrypted: false)
        defer { server.cleanup() }
        let a = try server.device(e2e: true)
        let (_, split) = try a.insertSplit(name: "Marco Segreto")
        let payment = try a.insertPayment(splitId: split.id, amount: Self.dec("12.34"))
        try await a.service.upload(context: a.context, remote: server.memory, userId: server.user)
        let before = try E2EVerifier.Snapshot(context: a.context, userId: server.user)

        let recovery = try E2EMigrator.makeRecoveryKey()
        let last = try #require(recovery.split(separator: "-").last)
        try await a.service.withE2EMigrator(context: a.context, authenticationReason: "", authenticateForTest: {}) {
            try await $0.enable(passphrase: "sentiero tra le betulle", recoveryKey: recovery, confirmation: String(last))
        }
        #expect(server.memory.e2eRows[server.user]?.state == .active)
        #expect(try await server.ids(.splits).isEmpty)
        #expect(try await server.ids(.splitPayments).isEmpty)
        let kinds = server.memory.records.values.filter { $0.userId == server.user }
        #expect(kinds.filter { $0.kind == "split" }.map(\.id) == [split.id])
        #expect(kinds.filter { $0.kind == "split_payment" }.map(\.id) == [payment.id])
        #expect(!kinds.contains { $0.payload.contains("Marco") })
        // A.5 punto 1: i conteggi mandano sempre i due kind nuovi.
        #expect(server.activationCounts?["split"] == 1)
        #expect(server.activationCounts?["split_payment"] == 1)

        try await a.service.withE2EMigrator(context: a.context, authenticationReason: "", authenticateForTest: {}) {
            try await $0.disable()
        }
        #expect(server.memory.e2eRows[server.user] == nil)
        #expect(server.memory.records.values.filter { $0.userId == server.user }.isEmpty)
        let plain = try await E2EVerifier.Snapshot(remote: server.memory, userId: server.user)
        _ = try E2EVerifier.verify(local: before, remote: plain)
        #expect(plain.splits?.first?.participants == split.participantsJSON)
    }

    @Test func enableWithoutSplitsKeepsTheOldFiveKindReceipt() async throws {
        let server = try Server(encrypted: false)
        defer { server.cleanup() }
        let a = try server.device(e2e: true)
        a.context.insert(Account(name: "Conto", type: .conto))
        try a.context.save()
        let snapshot = try E2EVerifier.Snapshot(context: a.context, userId: server.user)
        let receipt = try E2EVerifier.verify(local: snapshot, remote: snapshot)
        #expect(receipt.byKind.count == 5)
    }

    /// Collaudo S-80e, rischio (ii): Protezione attivata con spese divise su un server senza lo script.
    /// Deve fallire pulita: niente vault attivo, dati in chiaro e locali intatti.
    @Test func enableWithSplitsOnServerWithoutScriptFailsClean() async throws {
        let server = try Server(encrypted: false)
        defer { server.cleanup() }
        let a = try server.device(e2e: true)
        let (_, split) = try a.insertSplit()
        server.splitsMissing = true
        try await a.service.upload(context: a.context, remote: server, userId: server.user)
        let accounts = try await server.ids(.accounts)
        #expect(!accounts.isEmpty)

        let recovery = try E2EMigrator.makeRecoveryKey()
        let last = try #require(recovery.split(separator: "-").last)
        await #expect(throws: (any Error).self) {
            try await a.service.withE2EMigrator(context: a.context, authenticationReason: "", authenticateForTest: {}) {
                try await $0.enable(passphrase: "sentiero tra le betulle", recoveryKey: recovery, confirmation: String(last))
            }
        }
        #expect(server.memory.e2eRows[server.user]?.state != .active)
        #expect(try await server.ids(.accounts) == accounts)
        #expect(try a.splits().map(\.id) == [split.id])
    }

    @Test func oldBackupWithoutSplitKeysStillDecodes() throws {
        let json = #"{"accounts":[],"transactions":[],"budgets":[],"goals":[],"rules":[]}"#
        let snapshot = try VaultJSON.decoder.decode(E2EVerifier.Snapshot.self, from: Data(json.utf8))
        #expect(snapshot.splits == nil)
        #expect(snapshot.rows(.splits).isEmpty)
    }

    // MARK: - Caso 47

    @Test func clearLocalStoreRemovesSplitsAndTheirBase() async throws {
        let server = try Server(encrypted: false)
        defer { server.cleanup() }
        let a = try server.device()
        let (_, split) = try a.insertSplit()
        _ = try a.insertPayment(splitId: split.id, amount: 1)
        try await a.push()
        #expect(a.service.clearLocalStore(context: a.context))
        #expect(try a.splits().isEmpty)
        #expect(try a.payments().isEmpty)
        #expect(a.defaults.data(forKey: SyncBaseline.key) == nil)
    }

    // MARK: - Server finto S-80d (facoltativo)

    /// Prova sul filo contro `03_CODICE/bucktrail-android/scripts/fake-supabase.py`:
    /// `TEST_RUNNER_MT_FAKE_SUPABASE_URL=http://127.0.0.1:54321` (e `..._NOSPLITS_URL` per un server con `FAKE_NO_SPLITS=1`).
    @Test func fakeSupabaseWireRoundTrip() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let base = environment["MT_FAKE_SUPABASE_URL"].flatMap(URL.init(string:)) else { return }
        let (client, user) = try await Self.fakeClient(base)
        let server = try Server(encrypted: false)
        defer { server.cleanup() }
        let a = try server.device()
        let (_, split) = try a.insertSplit(name: "Zoë")
        split.archivedAt = Date(timeIntervalSince1970: 1_800_000_000.123)
        let payment = try a.insertPayment(splitId: split.id, amount: Self.dec("26.605"))
        try a.context.save()
        let plain = PlainRemote(client: client)
        try await a.service.upload(context: a.context, remote: plain, userId: user)
        let rows: [SBSplit] = try await plain.select(table: .splits, userId: user).filter { $0.id == split.id }
        #expect(rows.map(\.participants) == [split.participantsJSON])
        let payments: [SBSplitPayment] = try await plain.select(table: .splitPayments, userId: user)
            .filter { $0.id == payment.id }
        #expect(payments.count == 1)
        #expect(payments.first?.amount == Decimal(string: "26.61"))

        // Un-archive travels as explicit NULL.
        split.archivedAt = nil
        try a.context.save()
        try await a.service.upload(context: a.context, remote: plain, userId: user)
        let restored: [SBSplit] = try await plain.select(table: .splits, userId: user).filter { $0.id == split.id }
        #expect(restored.count == 1)
        #expect(restored.first?.archivedAt == nil)

        guard let noSplits = environment["MT_FAKE_SUPABASE_NOSPLITS_URL"].flatMap(URL.init(string:)) else { return }
        let (oldClient, oldUser) = try await Self.fakeClient(noSplits)
        let b = try server.device()
        _ = try b.insertSplit()
        let old = PlainRemote(client: oldClient)
        try await b.service.upload(context: b.context, remote: old, userId: oldUser)
        #expect(try await old.fetchIds(table: .accounts, userId: oldUser).isEmpty == false)
        #expect(b.baseline(for: oldUser).tables[SyncTable.splits.kind] == nil)
        // The vault accepts writes only under the live key: register one, then the kind check decides.
        let dek = SymmetricKey(size: .bits256)
        try await E2EServer(client: oldClient).insert(E2EServerRow(
            userId: oldUser, state: .migrating, version: 1, kdf: "pbkdf2-sha256",
            kdfIterations: VaultCrypto.defaultIterations, salt: "c2FsdA", wrappedKeyPassphrase: "eA",
            wrappedKeyRecovery: "eA", keyId: try VaultCrypto.keyId(dek: dek), updatedAt: "2026-11-29T10:00:00.000000Z"))
        let vault = VaultRemote(access: SupabaseVaultAccess(client: oldClient), dek: dek, owner: oldUser)
        do {
            try await vault.upsert([SBSplit(split, userId: oldUser)], table: .splits, userId: oldUser)
            Issue.record("Il vault senza lo script deve rifiutare il kind split")
        } catch {
            #expect(SyncTable.isUnavailableSplitTable(error, table: .splits), "\(type(of: error)): \(error)")
        }
    }

    private static func dec(_ text: String) -> Decimal { Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))! }

    private static func fakeClient(_ base: URL) async throws -> (SupabaseClient, UUID) {
        var request = URLRequest(url: base.appending(path: "auth/v1/token").appending(queryItems: [
            URLQueryItem(name: "grant_type", value: "password")
        ]))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(#"{"email":"demo@test.it","password":"password1"}"#.utf8)
        let (data, _) = try await URLSession.shared.data(for: request)
        struct Session: Decodable {
            struct User: Decodable { let id: UUID }
            let access_token: String
            let user: User
        }
        let session = try JSONDecoder().decode(Session.self, from: data)
        let token = session.access_token
        let client = SupabaseClient(supabaseURL: base, supabaseKey: "chiave-finta",
                                    options: SupabaseClientOptions(auth: .init(accessToken: { token })))
        return (client, session.user.id)
    }

    // MARK: - Fixture

    @MainActor
    final class Server: SyncRemote, E2EServerAccess, VaultAccess {
        let user = UUID()
        let memory = InMemoryRemote()
        let encrypted: Bool
        let dek = SymmetricKey(size: .bits256)
        var splitsMissing = false
        /// S-80f1: plain split tables reject the row with a check violation (23514).
        var plainSplitRowRejected = false
        var activationCounts: [String: Int]?
        /// S-80s: righe inviate per tabella (in chiaro e vault), per misurare cosa ogni sync rimanda.
        var upsertedRows: [String: Int] = [:]
        private var devices: [Device] = []

        init(encrypted: Bool) throws { self.encrypted = encrypted }

        /// What devices talk to: plain rows or the vault, both on the same in-memory server.
        var transport: any SyncRemote {
            encrypted ? VaultRemote(access: self, dek: dek, owner: user, scopeReads: true) : self
        }

        func device(schema: Schema = Schema(versionedSchema: SchemaV4.self), e2e: Bool = false) throws -> Device {
            let device = try Device(server: self, schema: schema, e2e: e2e)
            devices.append(device)
            return device
        }

        func cleanup() { devices.forEach { $0.cleanup() } }

        func ids(_ table: SyncTable) async throws -> Set<UUID> {
            if encrypted {
                return Set(memory.records.values.filter { $0.userId == user && $0.kind == table.kind }.map(\.id))
            }
            return try await memory.fetchIds(table: table, userId: user)
        }

        func seed<Row: SyncRow>(_ rows: [Row], table: SyncTable) async throws {
            try await transport.upsert(rows, table: table, userId: user)
        }

        func select<Row: SyncRow>(_ table: SyncTable) async throws -> [Row] {
            try await transport.select(table: table, userId: user)
        }

        func wipeSplitTables() async throws {
            for table in [SyncTable.splits, .splitPayments] {
                let ids = try await memory.fetchIds(table: table, userId: user)
                if !ids.isEmpty { try await memory.delete(ids: Array(ids), table: table, userId: user) }
                memory.records = memory.records.filter { $0.value.kind != table.kind }
            }
        }

        private func check(_ table: SyncTable) throws {
            if splitsMissing, table.isSplitTable {
                throw PostgrestError(code: "PGRST205", message: "Could not find the table")
            }
        }

        // SyncRemote (plain)
        func fetchIds(table: SyncTable, userId: UUID) async throws -> Set<UUID> {
            try check(table)
            return try await memory.fetchIds(table: table, userId: userId)
        }

        func select<Row: SyncRow>(table: SyncTable, userId: UUID) async throws -> [Row] {
            try check(table)
            return try await memory.select(table: table, userId: userId)
        }

        func upsert<Row: SyncRow>(_ rows: [Row], table: SyncTable, userId: UUID) async throws {
            try check(table)
            if plainSplitRowRejected, table.isSplitTable {
                throw PostgrestError(code: "23514", message: "new row for relation \"\(table.rawValue)\" violates check constraint")
            }
            upsertedRows[table.kind, default: 0] += rows.count
            try await memory.upsert(rows, table: table, userId: userId)
        }

        func delete(ids: [UUID], table: SyncTable, userId: UUID) async throws {
            try check(table)
            try await memory.delete(ids: ids, table: table, userId: userId)
        }

        // E2EServerAccess
        func lookup(userId: UUID) async throws -> E2EServerLookup { try await memory.lookup(userId: userId) }
        func insert(_ row: E2EServerRow) async throws { try await memory.insert(row) }
        func patch(_ changes: E2EServerPatch, userId: UUID) async throws { try await memory.patch(changes, userId: userId) }
        func delete(userId: UUID) async throws { try await memory.delete(userId: userId) }
        func rollbackActivation(ifCurrent row: E2EServerRow) async throws -> Bool {
            try await memory.rollbackActivation(ifCurrent: row)
        }
        func activate(ifCurrent row: E2EServerRow, generation: String, counts: [String: Int]) async throws -> Bool {
            activationCounts = counts
            return try await memory.activate(ifCurrent: row, generation: generation, counts: counts)
        }

        // VaultAccess: the vault check rejects the new kinds when the script is missing (23514).
        // The return script (A.3) does not touch the vault: rows stay readable, only the check can reject writes.
        func vaultIds(table: SyncTable, userId: UUID, keyId: String) async throws -> Set<UUID> {
            try await memory.vaultIds(table: table, userId: userId, keyId: keyId)
        }
        func vaultRows(table: SyncTable, userId: UUID, keyId: String?) async throws -> [VaultRecord] {
            try await memory.vaultRows(table: table, userId: userId, keyId: keyId)
        }
        func upsertVault(_ rows: [VaultRecord]) async throws {
            if splitsMissing, rows.contains(where: { $0.kind == "split" || $0.kind == "split_payment" }) {
                throw PostgrestError(code: "23514", message: "violates check constraint \"mt_vault_kind_check\"")
            }
            for row in rows { upsertedRows[row.kind, default: 0] += 1 }
            try await memory.upsertVault(rows)
        }
        func deleteVault(ids: [UUID], table: SyncTable, userId: UUID, keyId: String) async throws {
            try await memory.deleteVault(ids: ids, table: table, userId: userId, keyId: keyId)
        }
    }

    @MainActor
    final class Device {
        let server: Server
        let defaultsName = "SplitSyncTests.\(UUID())"
        let defaults: UserDefaults
        let store: ModelContainer
        let service: SyncService
        let backup = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let keyStore = E2EKeyStore()

        var context: ModelContext { store.mainContext }
        var baseline: SyncBaseline { baseline(for: server.user) }
        func baseline(for user: UUID) -> SyncBaseline { SyncBaseline.load(from: defaults, user: user) }

        init(server: Server, schema: Schema, e2e: Bool) throws {
            self.server = server
            defaults = try #require(UserDefaults(suiteName: defaultsName))
            defaults.set(server.user.uuidString, forKey: SyncService.lastUserKey)
            store = try ModelContainer(for: schema,
                                       configurations: ModelConfiguration.isolatedInMemory(schema: schema))
            service = SyncService(remote: server, userId: server.user, defaults: defaults,
                                  e2eLaunchArguments: ["-E2EEnabled", e2e ? "YES" : "NO"],
                                  e2eBackupDirectory: backup, e2eKeyStore: keyStore)
        }

        func cleanup() {
            defaults.removePersistentDomain(forName: defaultsName)
            try? keyStore.remove(userId: server.user)
            try? FileManager.default.removeItem(at: backup)
        }

        func push() async throws {
            try await service.upload(context: context, remote: server.transport, userId: server.user)
        }

        func pull() async throws {
            let saved = try await service.download(context: context, remote: server.transport, userId: server.user)
            #expect(saved)
        }

        func splits() throws -> [Split] { try context.fetch(FetchDescriptor<Split>()) }
        func payments() throws -> [SplitPayment] { try context.fetch(FetchDescriptor<SplitPayment>()) }

        @discardableResult
        func insertSplit(name: String = "Marco") throws -> (Transaction, Split) {
            let account = try context.fetch(FetchDescriptor<Account>()).first ?? {
                let account = Account(name: "Conto", type: .conto)
                context.insert(account)
                return account
            }()
            let expense = Transaction(name: "Regalo Leo", amount: 80, type: .uscita, account: account)
            context.insert(expense)
            let split = Split(expenseTransactionId: expense.id,
                              participants: [SplitParticipant(name: name, order: 0), SplitParticipant(order: 1)])
            context.insert(split)
            try context.save()
            service.markTransactionDirty(expense.id)
            return (expense, split)
        }

        func insertPayment(splitId: UUID, amount: Decimal,
                           kind: String = SplitLimits.paymentKindMoney) throws -> SplitPayment {
            let payment = SplitPayment(splitId: splitId, kind: kind, amount: amount,
                                       transactionId: kind == SplitLimits.paymentKindMoney ? UUID() : nil)
            context.insert(payment)
            try context.save()
            return payment
        }
    }
}
