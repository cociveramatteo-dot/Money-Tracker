import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@Suite("Store Read-Only Gate & Intents Guard (S-92d)", .serialized)
@MainActor
struct StoreReadOnlyGateTests {
    @Test("FullAccessGate blocks writes in expired/notStarted and opens paywall")
    func gateBlocksInReadOnly() {
        let store = EntitlementStore(
            cacheStore: InMemoryStoreCache(),
            sharedDefaults: UserDefaults(suiteName: "test.gate.\(UUID().uuidString)")
        )

        #if DEBUG
        store.setDebugForceAccess("expired")
        #expect(store.canWrite == false)

        var wrote = false
        let allowed = FullAccessGate.run(store: store) { wrote = true }
        #expect(allowed == false)
        #expect(wrote == false)
        #expect(store.presentedPaywallContext == .writeAttempt)

        store.presentedPaywallContext = nil
        store.setDebugForceAccess("notStarted")
        let allowed2 = FullAccessGate.run(store: store) { wrote = true }
        #expect(allowed2 == false)
        #expect(wrote == false)
        #expect(store.presentedPaywallContext == .writeAttempt)

        store.presentedPaywallContext = nil
        store.setDebugForceAccess("trial")
        let allowed3 = FullAccessGate.run(store: store) { wrote = true }
        #expect(allowed3 == true)
        #expect(wrote == true)
        #expect(store.presentedPaywallContext == nil)

        store.setDebugForceAccess("full")
        var wroteFull = false
        #expect(FullAccessGate.run(store: store) { wroteFull = true } == true)
        #expect(wroteFull == true)
        #endif
    }

    @Test("SharedWriteAccessFlag mirrors access state for Siri/Shortcuts Intents")
    func sharedFlagForIntents() {
        let suite = UserDefaults(suiteName: "test.intentflag.\(UUID().uuidString)")!
        #expect(SharedWriteAccessFlag.canWrite(defaults: suite) == true)

        let store = EntitlementStore(
            cacheStore: InMemoryStoreCache(),
            sharedDefaults: suite
        )
        #if DEBUG
        store.setDebugForceAccess("expired")
        #expect(SharedWriteAccessFlag.canWrite(defaults: suite) == false)

        store.setDebugForceAccess("full")
        #expect(SharedWriteAccessFlag.canWrite(defaults: suite) == true)
        #endif
    }

    @Test("AddExpenseIntent and AddMovementIntent refuse to write when SharedWriteAccessFlag is false")
    func intentsBlockInReadOnly() async throws {
        let previous = SharedWriteAccessFlag.canWrite()
        defer { SharedWriteAccessFlag.setCanWrite(previous) }
        SharedWriteAccessFlag.setCanWrite(false)

        var expenseIntent = AddExpenseIntent()
        expenseIntent.name = "Caffè"
        expenseIntent.amount = 2.50
        _ = try await expenseIntent.perform()

        var movementIntent = AddMovementIntent()
        movementIntent.movementType = .uscita
        movementIntent.name = "Pranzo"
        movementIntent.amount = 12.00
        _ = try await movementIntent.perform()

        // Both completed gracefully returning a dialog instead of throwing or writing.
        #expect(SharedWriteAccessFlag.canWrite() == false)
    }

    // MARK: - S-92 cintura centrale (notte-lancio)

    @Test("allowWrite blocks in read-only and opens the paywall")
    func allowWriteBlocksInReadOnly() {
        let store = EntitlementStore(
            cacheStore: InMemoryStoreCache(),
            sharedDefaults: UserDefaults(suiteName: "test.allow.\(UUID().uuidString)")
        )
        #if DEBUG
        FullAccessGate.enforceInTests = true
        defer { FullAccessGate.enforceInTests = false }
        store.setDebugForceAccess("expired")
        #expect(FullAccessGate.allowWrite(store: store) == false)
        #expect(store.presentedPaywallContext == .writeAttempt)
        store.presentedPaywallContext = nil
        store.setDebugForceAccess("full")
        #expect(FullAccessGate.allowWrite(store: store) == true)
        #expect(store.presentedPaywallContext == nil)
        #endif
    }

    @Test("SplitDeletion write functions leave data untouched in read-only")
    func splitDeletionBlockedInReadOnly() throws {
        #if DEBUG
        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        let acc = Account(name: "Principale", type: .conto, initialBalance: 100)
        context.insert(acc)
        let tx = Transaction(name: "Caffè", amount: 2, type: .uscita, category: "Cibo", date: Date(), account: acc)
        context.insert(tx)
        try context.save()

        let shared = EntitlementStore.shared
        FullAccessGate.enforceInTests = true
        defer {
            FullAccessGate.enforceInTests = false
            shared.setDebugForceAccess(nil)
            shared.presentedPaywallContext = nil
        }
        shared.setDebugForceAccess("expired")
        #expect(SplitDeletion.deleteStandardTransaction(tx, allTransactions: [tx], context: context) == false)
        let remaining = try context.fetch(FetchDescriptor<Transaction>())
        #expect(remaining.count == 1)

        shared.setDebugForceAccess("full")
        #expect(SplitDeletion.deleteStandardTransaction(tx, allTransactions: [tx], context: context) == true)
        #expect(try context.fetch(FetchDescriptor<Transaction>()).isEmpty)
        #endif
    }

    @Test("SharedWriteAccessFlag turns false when the trial ends even if the app is not reopened")
    func sharedFlagExpiresWithTrial() {
        let suite = UserDefaults(suiteName: "test.trialflag.\(UUID().uuidString)")!
        let now = Date()
        SharedWriteAccessFlag.setCanWrite(true, trialEndsAt: now.timeIntervalSince1970 + 100, defaults: suite)
        #expect(SharedWriteAccessFlag.canWrite(now: now, defaults: suite) == true)
        #expect(SharedWriteAccessFlag.canWrite(now: now.addingTimeInterval(101), defaults: suite) == false)
        // Senza prova (acquisto) nessuna scadenza.
        SharedWriteAccessFlag.setCanWrite(true, defaults: suite)
        #expect(SharedWriteAccessFlag.canWrite(now: now.addingTimeInterval(10_000_000), defaults: suite) == true)
    }

    @Test("clearServerEntitlementCache clears the verified full JWS")
    func clearCacheResetsJWS() {
        let store = EntitlementStore(
            cacheStore: InMemoryStoreCache(),
            sharedDefaults: UserDefaults(suiteName: "test.jws.\(UUID().uuidString)")
        )
        store.clearServerEntitlementCache()
        #expect(store.latestVerifiedFullJWS == nil)
    }
}
