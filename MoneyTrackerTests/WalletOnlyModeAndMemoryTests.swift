import Foundation
import Testing
@testable import MoneyTracker

@Suite("S-93a Wallet-Only Mode, 4-Digit Rules (a-d), Migration & Manual Memory")
struct WalletOnlyModeAndMemoryTests {
    private func makeStore() throws -> (BankInboxStore, MemoryService, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("s93a-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let mem = MemoryService(directoryURL: dir, accessMode: .readWrite)
        let store = BankInboxStore(
            fileURL: dir.appendingPathComponent("bank-inbox-v1.json"),
            profilesProvider: { [] },
            memoryService: mem
        )
        return (store, mem, dir)
    }

    private func walletEnvelope(last4: String, merchant: String = "Bar Mario", amount: String = "4,50 €", at: Int64 = 1_765_000_000) -> BankNotificationEnvelope {
        BankNotificationEnvelope(
            channel: .iosWallet,
            sourceId: BankAccountDirectory.appleWalletSourceId,
            sourceLabel: "Apple Wallet",
            title: "Apple Pay",
            subtitle: "",
            body: "Pagamento \(amount) presso \(merchant)",
            postedAtEpochSeconds: at,
            instrumentHint: "Visa •••• \(last4)"
        )
    }

    @Test("Feature flag disables generic notifications and hides RegisterFromNotificationIntent while Wallet works")
    func featureFlagBlocksGenericWhileWalletWorks() async throws {
        #expect(BankFeatureFlags.genericNotificationsEnabled == false)
        #expect(BankFeatureFlags.memoryPanelEnabled == false)

        let (store, _, dir) = try makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        await store.setEnabled(true)

        let generic = BankNotificationEnvelope(
            channel: .iosNotification,
            sourceId: "unicredit",
            sourceLabel: "UniCredit",
            title: "Pagamento carta",
            subtitle: "",
            body: "Pagamento di 12,50 EUR carta ***2813 presso ESSELUNGA",
            postedAtEpochSeconds: 1_765_000_000
        )
        let blocked = await store.ingest(envelope: generic, requiresEnabled: true, fromAutomation: true)
        #expect(blocked == nil)

        let blockedDirect = await store.ingest(envelope: generic)
        #expect(blockedDirect == nil)

        let walletDraft = await store.ingest(envelope: walletEnvelope(last4: "2813"), requiresEnabled: true)
        #expect(walletDraft != nil)
        #expect(walletDraft?.last4 == "2813")
        #expect(walletDraft?.amountCents == 450)
        let snap = await store.currentSnapshot()
        #expect(snap.visibleActiveDrafts.count == 1)
    }

    @Test("La notifica di Wallet letta dal comando pronto diventa una bozza; quelle delle banche no")
    @MainActor
    func walletNotificationFromReadyShortcut() async throws {
        let (store, _, dir) = try makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        await store.setEnabled(true)

        let bank = await RegisterFromNotificationIntent.saveWalletNotification(
            title: "Pagamento carta", body: "Pagamento di 12,50 EUR presso ESSELUNGA", appName: "UniCredit", store: store)
        #expect(bank == nil)

        let ticket = await RegisterFromNotificationIntent.saveWalletNotification(
            title: "Trenitalia", body: "Il tuo biglietto è stato aggiornato", appName: "BANK_NAME", store: store)
        #expect(ticket == nil)

        // Il formato vero: nome carta, negozio con città, importo.
        let draft = try #require(await RegisterFromNotificationIntent.saveWalletNotification(
            title: "buddy", body: "McDonald's. Fidenza, Emilia-Romagna\n15,89 €", appName: "BANK_NAME", store: store))
        #expect(draft.amountCents == 1589)
        #expect(draft.cleanedMerchant?.localizedCaseInsensitiveContains("McDonald") == true)
        #expect(draft.cleanedMerchant?.localizedCaseInsensitiveContains("Fidenza") == false)

        // iOS separa importo e simbolo con spazi non separabili.
        for space in ["\u{00A0}", "\u{202F}"] {
            let spaced = try #require(await RegisterFromNotificationIntent.saveWalletNotification(
                title: "buddy", body: "Terminus Food\n3,50\(space)€", appName: "Wallet", store: store))
            #expect(spaced.amountCents == 350)
        }

        // Alla conferma il nome della carta resta legato al conto, anche con la modalità a 4 cifre attiva.
        let buddy = Account(name: "Conto buddy", type: .carta)
        let other = Account(name: "Altra carta", type: .carta)
        #expect(await store.markConfirmed(draftId: draft.id, linkedTransactionId: nil, accountId: buddy.id.uuidString))
        let next = try #require(await RegisterFromNotificationIntent.saveWalletNotification(
            title: "buddy", body: "Conad\n7,20 €", appName: "BANK_NAME", store: store))
        let snapshot = await store.currentSnapshot()
        let association = BankDraftAccounts(accounts: [buddy, other], snapshot: snapshot).resolveAssociation(next)
        #expect(association.accountId == buddy.id)
        #expect(snapshot.isWalletEnabled(for: buddy.id))

        // A mano: il nome passa all'altro conto e il primo, rimasto senza, si spegne.
        #expect(await store.saveWalletNames(["Buddy"], for: other.id))
        var moved = await store.currentSnapshot()
        #expect(moved.walletNames(for: other.id) == ["BUDDY"])
        #expect(moved.isWalletEnabled(for: other.id) && !moved.isWalletEnabled(for: buddy.id))
        #expect(await store.saveWalletNames([], for: other.id))
        moved = await store.currentSnapshot()
        #expect(!moved.isWalletEnabled(for: other.id))
    }

    @Test("Wallet 4-digit rules (a), (c), (d), validation, edit, delete and duplicate conflict resolution")
    @MainActor
    func walletRulesACDValidationAndDuplicates() async throws {
        let (store, _, dir) = try makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        await store.setEnabled(true)

        let accA = Account(name: "Carta Principale", type: .carta)
        let accB = Account(name: "Carta Secondaria", type: .carta)
        let activeIDs: Set<UUID> = [accA.id, accB.id]

        // Validazione: solo esattamente 4 cifre numeriche ASCII
        #expect(await store.addWalletDigits("123", for: accA.id, activeAccountIds: activeIDs) == .invalidDigits)
        #expect(await store.addWalletDigits("12345", for: accA.id, activeAccountIds: activeIDs) == .invalidDigits)
        #expect(await store.addWalletDigits("12ab", for: accA.id, activeAccountIds: activeIDs) == .invalidDigits)
        #expect(await store.addWalletDigits("١٢٣٤", for: accA.id, activeAccountIds: activeIDs) == .invalidDigits)

        // Regola (a): inserire 4 cifre accende Wallet sul conto e fa riconoscere le notifiche
        #expect(await store.addWalletDigits("2813", for: accA.id, activeAccountIds: activeIDs) == .saved)
        var snap = await store.currentSnapshot()
        #expect(snap.isWalletEnabled(for: accA.id) == true)
        #expect(snap.walletActiveDigits(for: accA.id) == ["2813"])

        let d1 = try #require(await store.ingest(envelope: walletEnvelope(last4: "2813", at: 1_765_000_100), requiresEnabled: true))
        snap = await store.currentSnapshot()
        let assoc1 = BankDraftAccounts(accounts: [accA, accB], snapshot: snap).resolveAssociation(d1)
        #expect(assoc1.state == .verified)
        #expect(assoc1.accountId == accA.id)

        // Duplicato stesso conto
        #expect(await store.addWalletDigits("2813", for: accA.id, activeAccountIds: activeIDs) == .duplicateInSameAccount)

        // Duplicato su un altro conto: bloccato finché non si sceglie moveFromConflict: true
        #expect(await store.addWalletDigits("2813", for: accB.id, activeAccountIds: activeIDs) == .conflictWithAccount(accA.id))
        #expect(await store.addWalletDigits("2813", for: accB.id, activeAccountIds: activeIDs, moveFromConflict: true) == .saved)
        snap = await store.currentSnapshot()
        #expect(snap.walletActiveDigits(for: accA.id) == [])
        #expect(snap.walletActiveDigits(for: accB.id) == ["2813"])

        // Modifica e rimozione cifre
        #expect(await store.editWalletDigits(oldDigits: "2813", newRawDigits: "4455", for: accB.id, activeAccountIds: activeIDs) == .saved)
        #expect(await store.addWalletDigits("6677", for: accB.id, activeAccountIds: activeIDs) == .saved)
        snap = await store.currentSnapshot()
        #expect(snap.walletActiveDigits(for: accB.id) == ["4455", "6677"])
        #expect(await store.removeWalletDigits("4455", for: accB.id) == true)
        snap = await store.currentSnapshot()
        #expect(snap.walletActiveDigits(for: accB.id) == ["6677"])

        // Regola (c): spegnimento -> finché spento le notifiche con quelle cifre non vengono assegnate al conto
        #expect(await store.setWalletAccountEnabled(accountId: accB.id, enabled: false) == true)
        snap = await store.currentSnapshot()
        #expect(snap.isWalletEnabled(for: accB.id) == false)
        #expect(snap.walletActiveDigits(for: accB.id) == [])
        let dOff = try #require(await store.ingest(envelope: walletEnvelope(last4: "6677", at: 1_765_000_200), requiresEnabled: true))
        snap = await store.currentSnapshot()
        let assocOff = BankDraftAccounts(accounts: [accA, accB], snapshot: snap).resolveAssociation(dOff)
        #expect(assocOff.state == .choose)
        #expect(assocOff.accountId == nil)

        // Regola (d): riaccensione da spento -> tutte le 4 cifre registrate si azzerano
        #expect(await store.setWalletAccountEnabled(accountId: accB.id, enabled: true) == true)
        snap = await store.currentSnapshot()
        #expect(snap.isWalletEnabled(for: accB.id) == true)
        #expect(snap.walletActiveDigits(for: accB.id) == [])
        let dReOn = try #require(await store.ingest(envelope: walletEnvelope(last4: "6677", at: 1_765_000_300), requiresEnabled: true))
        snap = await store.currentSnapshot()
        let assocReOn = BankDraftAccounts(accounts: [accA, accB], snapshot: snap).resolveAssociation(dReOn)
        #expect(assocReOn.state == .choose)
        #expect(assocReOn.accountId == nil)
    }

    @Test("Wallet rule (b): associating an unknown Wallet draft turns the account ON and saves its 4 digits")
    @MainActor
    func walletRuleBFromDraftConfirmation() async throws {
        let (store, _, dir) = try makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        await store.setEnabled(true)

        let acc = Account(name: "Carta Apple Pay", type: .carta)
        var snap = await store.currentSnapshot()
        #expect(snap.isWalletEnabled(for: acc.id) == false)

        let draft = try #require(await store.ingest(envelope: walletEnvelope(last4: "9876", at: 1_765_001_000), requiresEnabled: true))
        snap = await store.currentSnapshot()
        let before = BankDraftAccounts(accounts: [acc], snapshot: snap).resolveAssociation(draft)
        #expect(before.state == .choose)
        #expect(before.accountId == nil)

        let ok = await store.markConfirmed(
            draftId: draft.id,
            linkedTransactionId: UUID().uuidString,
            accountId: acc.id.uuidString,
            rememberIdentifier: true,
            nowEpochSeconds: 1_765_001_050
        )
        #expect(ok == true)

        snap = await store.currentSnapshot()
        #expect(snap.isWalletEnabled(for: acc.id) == true)
        #expect(snap.walletActiveDigits(for: acc.id) == ["9876"])

        let nextDraft = try #require(await store.ingest(envelope: walletEnvelope(last4: "9876", merchant: "Bar Due", at: 1_765_002_000), requiresEnabled: true))
        snap = await store.currentSnapshot()
        let after = BankDraftAccounts(accounts: [acc], snapshot: snap).resolveAssociation(nextDraft)
        #expect(after.state == .verified)
        #expect(after.accountId == acc.id)
    }

    @Test("Migration preserves existing 4-digit associations and safely ignores bank profiles/aliases/archived accounts")
    @MainActor
    func migrationPreserves4DigitsAndIgnoresLegacyGeneric() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("s93a-mig-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let acc1 = Account(name: "Fineco", type: .conto)
        let acc2 = Account(name: "UniCredit", type: .conto)
        let archived = Account(name: "Vecchio Conto", type: .conto)
        archived.isArchived = true

        // Simula dati reali pre-S-93a su disco (JSON + SQLite MemoryService)
        let inboxURL = dir.appendingPathComponent("bank-inbox-v1.json")
        var legacySnap = BankInboxSnapshot()
        legacySnap.enabled = true
        legacySnap.accountConnections = [
            acc1.id.uuidString: BankNotificationConnection(enabled: true, bank: "Fineco"),
            acc2.id.uuidString: BankNotificationConnection(enabled: true, bank: "UniCredit")
        ]
        legacySnap.cardLinks = [
            BankCardLink(sourceId: "unicredit", last4: "5544", accountId: acc2.id.uuidString)
        ]
        try JSONEncoder().encode(legacySnap).write(to: inboxURL)

        let mem = MemoryService(directoryURL: dir, accessMode: .readWrite)
        _ = await mem.correctAccount(sourceKey: "fineco", kind: .card, suffix: "2813", accountId: acc1.id.uuidString, eventId: "e1", at: 100)
        _ = await mem.correctAccount(sourceKey: "wallet", kind: .walletCard, suffix: "7711", accountId: acc1.id.uuidString, eventId: "e2", at: 200)
        _ = await mem.correctAccount(sourceKey: "unicredit", kind: .sourceOnly, suffix: "", accountId: acc2.id.uuidString, eventId: "e3", at: 300)
        _ = await mem.correctAccount(sourceKey: "wallet", kind: .alias, suffix: "VISA GOLD", accountId: acc2.id.uuidString, eventId: "e4", at: 300)
        _ = await mem.correctAccount(sourceKey: "unicredit", kind: .account, suffix: "AB12", accountId: acc2.id.uuidString, eventId: "e5", at: 300)
        _ = await mem.correctAccount(sourceKey: "unicredit", kind: .card, suffix: "9999", accountId: archived.id.uuidString, eventId: "e6", at: 300)

        let store = BankInboxStore(fileURL: inboxURL, profilesProvider: { [] }, memoryService: mem)
        let activeIDs: Set<UUID> = [acc1.id, acc2.id]
        let migrated = await store.migrateWalletAssociationsIfNeeded(activeAccountIds: activeIDs)
        #expect(migrated == true)

        let snap = await store.currentSnapshot()
        #expect(snap.walletMigrationVersion == 1)
        #expect(snap.isWalletEnabled(for: acc1.id) == true)
        #expect(snap.walletActiveDigits(for: acc1.id) == ["2813", "7711"])
        #expect(snap.isWalletEnabled(for: acc2.id) == true)
        #expect(snap.walletActiveDigits(for: acc2.id) == ["5544"])
        #expect(snap.isWalletEnabled(for: archived.id) == false)

        // Idempotenza
        #expect(await store.migrateWalletAssociationsIfNeeded(activeAccountIds: activeIDs) == false)
    }

    @Test("Manual movement memory updates in real time and suggests account + recurring amount")
    func manualMovementMemoryExtensions() async throws {
        let (_, mem, dir) = try makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let accA = UUID().uuidString
        let accB = UUID().uuidString
        let catId = UUID().uuidString
        let activeIDs: Set<String> = [accA, accB]

        await MemoryReuse.recordManualMovement(
            name: "Spotify",
            direction: .out,
            categoryId: catId,
            accountId: accB,
            amount: Decimal(string: "10.99")!,
            at: Date(timeIntervalSince1970: 1_765_000_000),
            service: mem
        )

        let suggestedAcc = await MemoryReuse.account(for: "Spotify", direction: .out, activeAccountIds: activeIDs, service: mem)
        #expect(suggestedAcc == accB)
        let firstAmt = await MemoryReuse.recurringAmountCents(for: "Spotify", direction: .out, service: mem)
        #expect(firstAmt == nil)

        await MemoryReuse.recordManualMovement(
            name: "Spotify",
            direction: .out,
            categoryId: catId,
            accountId: accB,
            amount: Decimal(string: "10.99")!,
            at: Date(timeIntervalSince1970: 1_765_100_000),
            service: mem
        )
        let secondAmt = await MemoryReuse.recurringAmountCents(for: "Spotify", direction: .out, service: mem)
        #expect(secondAmt == 1099)

        // Conto archiviato non viene più suggerito
        let archivedCheck = await MemoryReuse.account(for: "Spotify", direction: .out, activeAccountIds: [accA], service: mem)
        #expect(archivedCheck == nil)
    }
}
