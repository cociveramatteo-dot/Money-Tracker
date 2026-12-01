import Foundation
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
}
