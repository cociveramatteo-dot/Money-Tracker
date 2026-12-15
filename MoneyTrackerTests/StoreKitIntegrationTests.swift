import Foundation
import StoreKitTest
import Testing
@testable import MoneyTracker

private nonisolated struct FixedClockProvider: SystemClockProviding {
    let epoch: TimeInterval
    let uptime: TimeInterval
    let boot: String

    func deviceEpochSeconds() -> TimeInterval { epoch }
    func uptimeSeconds() -> TimeInterval { uptime }
    func bootIdentifier() -> String { boot }
}

private nonisolated struct StubServerTimeClient: ServerTimeFetching {
    let value: TimeInterval?
    func fetchServerEpochSeconds() async -> TimeInterval? { value }
}

private nonisolated final class StubStoreGateway: StoreKitGateway, @unchecked Sendable {
    var products: [StoreProductInfo] = []
    var productsError: Error?
    var snapshot: StoreEntitlementSnapshot = .empty
    var snapshotError: Error?
    var purchaseOutcome: StorePurchaseOutcome = .userCancelled
    var syncError: Error?
    var unfinishedFinishedCount = 0

    func fetchProducts(ids: [String]) async throws -> [StoreProductInfo] {
        if let productsError { throw productsError }
        return products
    }

    func readEntitlementSnapshot() async throws -> StoreEntitlementSnapshot {
        if let snapshotError { throw snapshotError }
        return snapshot
    }

    func finishUnfinishedVerifiedTransactions() async {
        unfinishedFinishedCount += 1
    }

    func purchase(productID: String, appAccountToken: UUID?) async -> StorePurchaseOutcome {
        purchaseOutcome
    }

    func syncAppStore() async throws {
        if let syncError { throw syncError }
    }

    func observeTransactionUpdates(onVerifiedUpdate: @escaping @MainActor @Sendable () async -> Void) -> Task<Void, Never> {
        Task {}
    }
}

@Suite("StoreKit 2 Integration & EntitlementStore (S-92b)", .serialized)
@MainActor
struct StoreKitIntegrationTests {
    private func storekitFileURL() -> URL {
        if let bundled = Bundle.main.url(forResource: "Bucktrail", withExtension: "storekit") {
            return bundled
        }
        return URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // MoneyTrackerTests
            .deletingLastPathComponent() // repo root
            .appendingPathComponent("MoneyTracker/Store/Bucktrail.storekit")
    }

    /// Dipende dal daemon StoreKit del simulatore, che a volte non risponde e blocca la suite per 600 s.
    /// Il negozio è spento in Release (S-92): si accende solo a richiesta con `TEST_RUNNER_RUN_STOREKIT_E2E=1 xcodebuild test …`.
    @Test("SKTestSession loads products, purchases trial & full, handles Ask to Buy and refund",
          .enabled(if: ProcessInfo.processInfo.environment["RUN_STOREKIT_E2E"] == "1", "StoreKit E2E a richiesta (RUN_STOREKIT_E2E=1)"))
    func storeKitSessionEndToEnd() async throws {
        let session = try SKTestSession(contentsOf: storekitFileURL())
        defer { session.clearTransactions() }
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        // Lascia al daemon StoreKit il tempo di applicare lo stato pulito prima di leggere i prodotti.
        try? await Task.sleep(nanoseconds: 500_000_000)

        let gateway = LiveStoreKitGateway()
        let cache = InMemoryStoreCache()
        let store = EntitlementStore(
            gateway: gateway,
            cacheStore: cache,
            clockProvider: LiveSystemClockProvider(),
            serverTimeClient: StubServerTimeClient(value: nil),
            sharedDefaults: UserDefaults(suiteName: "test.storekit.\(UUID().uuidString)")
        )
        let updatesTask = gateway.observeTransactionUpdates { }
        defer { updatesTask.cancel() }

        // 1. Products load with dynamic displayPrice (never hardcoded)
        // Nella suite completa (119 suite parallele) lo StoreKit locale può rispondere in ritardo:
        // si interroga fino a 30 s (poll, non una pausa fissa); i prodotti devono comunque arrivare.
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline {
            await store.loadProducts()
            if store.fullProduct != nil && store.trialProduct != nil { break }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        #expect(store.fullProduct?.id == StoreConfig.fullProductID)
        #expect(store.fullProduct?.displayPrice.isEmpty == false)
        #expect(store.trialProduct?.id == StoreConfig.trialProductID)

        // 2. Initial state without transactions is notStarted
        await store.refresh(isDemo: false)
        #expect(store.access == .notStarted)
        #expect(store.canWrite == false)

        // 3. Buy 0 EUR trial -> active trial
        await store.startTrial(userID: UUID())
        if case .trial(_, let remaining) = store.access {
            #expect(remaining > 6 * 86400)
            #expect(store.canWrite == true)
        } else {
            Issue.record("Expected .trial after buying trial7d, got \(store.access)")
        }

        // 4. Buy full -> full(.purchased) + cache updated
        await store.purchaseFull(userID: UUID())
        #expect(store.access == .full(.purchased))
        #expect(cache.load().cachedFullPurchase == true)
        #expect(store.justUnlockedReason == .purchased)

        // 5. Refund full -> revoked -> falls back to active trial & clears cache
        if let fullTx = session.allTransactions().first(where: { $0.productIdentifier == StoreConfig.fullProductID }) {
            try session.refundTransaction(identifier: fullTx.identifier)
            for _ in 0..<20 {
                await store.refresh(isDemo: false)
                if cache.load().cachedFullPurchase == false { break }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            #expect(cache.load().cachedFullPurchase == false)
            if case .trial = store.access {
                // OK: fell back to active trial
            } else {
                Issue.record("Expected fallback to .trial after refunding full during trial, got \(store.access)")
            }
        } else {
            Issue.record("Expected full transaction in SKTestSession")
        }

        // 6. Ask to Buy -> pending (does NOT unlock) -> approve -> full(.purchased)
        session.clearTransactions()
        session.askToBuyEnabled = true
        await store.refresh(isDemo: false)
        #expect(store.access == .notStarted)

        await store.purchaseFull(userID: UUID())
        #expect(store.purchasePending == true)
        #expect(store.access == .notStarted)

        if let pendingTx = session.allTransactions().first(where: { $0.productIdentifier == StoreConfig.fullProductID }) {
            try session.approveAskToBuyTransaction(identifier: pendingTx.identifier)
            for _ in 0..<20 {
                await store.refresh(isDemo: false)
                if store.access == .full(.purchased) { break }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            #expect(store.access == .full(.purchased))
            #expect(store.purchasePending == false)
        } else {
            Issue.record("Expected pending Ask to Buy transaction")
        }
    }

    @Test("E6 cache protects paid user when StoreKit fails; missing products never invent price")
    func errorResilienceAndNoInventedPrice() async {
        struct FakeErr: Error {}
        let gateway = StubStoreGateway()
        gateway.productsError = FakeErr()
        gateway.snapshotError = FakeErr()

        var initial = StorePersistedCache()
        initial.cachedFullPurchase = true
        let cache = InMemoryStoreCache(initial: initial)

        let store = EntitlementStore(
            gateway: gateway,
            cacheStore: cache,
            clockProvider: FixedClockProvider(epoch: 1_796_119_200, uptime: 100, boot: "b1"),
            serverTimeClient: StubServerTimeClient(value: nil),
            sharedDefaults: UserDefaults(suiteName: "test.storekit.err.\(UUID().uuidString)")
        )

        await store.refresh(isDemo: false)
        #expect(store.fullProduct == nil)
        #expect(store.access == .full(.cached))
        #expect(store.canWrite == true)
    }

    @Test("Logout clears server grant cache without erasing local store cache")
    func logoutClearsServerGrantOnly() async {
        let gateway = StubStoreGateway()
        gateway.snapshot = .empty
        let cache = InMemoryStoreCache()
        let store = EntitlementStore(
            gateway: gateway,
            cacheStore: cache,
            clockProvider: FixedClockProvider(epoch: 1_796_119_200, uptime: 100, boot: "b1"),
            serverTimeClient: StubServerTimeClient(value: nil),
            sharedDefaults: UserDefaults(suiteName: "test.storekit.logout.\(UUID().uuidString)")
        )

        store.applyServerEntitlement(userID: "u1", grantState: .otherPlatform, trialStartedAtEpochSeconds: nil)
        #expect(store.access == .full(.otherPlatform))

        store.clearServerEntitlementCache()
        #expect(store.access == .notStarted)
        #expect(cache.load().serverEntitlement == nil)
    }

    @Test("Unverified purchase returns clear error without unlocking")
    func unverifiedPurchaseDoesNotUnlock() async {
        let gateway = StubStoreGateway()
        gateway.purchaseOutcome = .unverified
        let store = EntitlementStore(
            gateway: gateway,
            cacheStore: InMemoryStoreCache(),
            clockProvider: FixedClockProvider(epoch: 1_796_119_200, uptime: 100, boot: "b1"),
            serverTimeClient: StubServerTimeClient(value: nil),
            sharedDefaults: UserDefaults(suiteName: "test.storekit.unv.\(UUID().uuidString)")
        )

        await store.refresh(isDemo: false)
        await store.purchaseFull(userID: nil)
        #expect(store.lastError == .unverifiedPurchase)
        #expect(store.access == .notStarted)
    }
}
