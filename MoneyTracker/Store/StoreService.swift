import Foundation
import OSLog
import StoreKit

nonisolated struct StoreProductInfo: Equatable, Sendable {
    let id: String
    let displayName: String
    let description: String
    let displayPrice: String
}

nonisolated struct StoreEntitlementSnapshot: Equatable, Sendable {
    let fullPurchaseState: StorePurchaseState
    let fullJWSRepresentation: String?
    let fullOriginalTransactionID: String?
    let fullIsFamilyShared: Bool
    let trialPurchaseDateEpochSeconds: TimeInterval?

    static let empty = StoreEntitlementSnapshot(
        fullPurchaseState: .none,
        fullJWSRepresentation: nil,
        fullOriginalTransactionID: nil,
        fullIsFamilyShared: false,
        trialPurchaseDateEpochSeconds: nil
    )

    static let unknown = StoreEntitlementSnapshot(
        fullPurchaseState: .unknown,
        fullJWSRepresentation: nil,
        fullOriginalTransactionID: nil,
        fullIsFamilyShared: false,
        trialPurchaseDateEpochSeconds: nil
    )
}

nonisolated enum StorePurchaseOutcome: Equatable, Sendable {
    case verified(productID: String, jwsRepresentation: String, purchaseDateEpochSeconds: TimeInterval, isFamilyShared: Bool)
    case unverified
    case pending
    case userCancelled
    case productUnavailable
    case failed(String)
}

nonisolated protocol StoreKitGateway: Sendable {
    func fetchProducts(ids: [String]) async throws -> [StoreProductInfo]
    func readEntitlementSnapshot() async throws -> StoreEntitlementSnapshot
    func finishUnfinishedVerifiedTransactions() async
    func purchase(productID: String, appAccountToken: UUID?) async -> StorePurchaseOutcome
    func syncAppStore() async throws
    func observeTransactionUpdates(onVerifiedUpdate: @escaping @MainActor @Sendable () async -> Void) -> Task<Void, Never>
}

/// Implementazione StoreKit 2 reale (§8.1).
/// Nessun log di JWS, token o `user_id` completo (§18.2.6).
nonisolated final class LiveStoreKitGateway: StoreKitGateway, @unchecked Sendable {
    private static let logger = Logger(subsystem: "com.bucktrail.app", category: "StoreKit")

    func fetchProducts(ids: [String]) async throws -> [StoreProductInfo] {
        let products = try await Product.products(for: ids)
        return products.map { product in
            StoreProductInfo(
                id: product.id,
                displayName: product.displayName,
                description: product.description,
                displayPrice: product.displayPrice
            )
        }
    }

    func finishUnfinishedVerifiedTransactions() async {
        for await result in StoreKit.Transaction.unfinished {
            switch result {
            case .verified(let transaction):
                await transaction.finish()
            case .unverified(_, _):
                // Ignorata senza finish e senza PII nei log (§8.1.1)
                Self.logger.warning("Unfinished transaction failed verification; skipped without finish.")
            }
        }
    }

    func readEntitlementSnapshot() async throws -> StoreEntitlementSnapshot {
        var fullState: StorePurchaseState = .none
        var fullJWS: String?
        var fullOrigID: String?
        var fullFamilyShared = false
        var trialStart: TimeInterval?

        // Controlla currentEntitlements (include acquisti attivi non revocati)
        for await result in StoreKit.Transaction.currentEntitlements {
            switch result {
            case .verified(let tx):
                if tx.productID == StoreConfig.fullProductID {
                    if tx.revocationDate != nil {
                        fullState = .revoked
                    } else {
                        fullState = .owned
                        fullJWS = result.jwsRepresentation
                        fullOrigID = String(tx.originalID)
                        fullFamilyShared = (tx.ownershipType == .familyShared)
                    }
                } else if tx.productID == StoreConfig.trialProductID {
                    if tx.revocationDate == nil {
                        let ts = tx.purchaseDate.timeIntervalSince1970
                        if let existing = trialStart {
                            trialStart = min(existing, ts)
                        } else {
                            trialStart = ts
                        }
                    }
                }
            case .unverified:
                Self.logger.warning("Current entitlement failed verification; ignored.")
            }
        }

        // Se non è owned in currentEntitlements, controlla StoreKit.Transaction.latest per rilevare
        // eventuali revoche/rimborsi espliciti di bucktrail.full (regola 3 §6.2)
        if fullState == .none {
            if let latest = await StoreKit.Transaction.latest(for: StoreConfig.fullProductID) {
                if case .verified(let tx) = latest, tx.revocationDate != nil {
                    fullState = .revoked
                }
            }
        }

        // Anche per la prova: se mai revocata o non in currentEntitlements ma presente in latest
        if trialStart == nil {
            if let latestTrial = await StoreKit.Transaction.latest(for: StoreConfig.trialProductID),
               case .verified(let tx) = latestTrial,
               tx.revocationDate == nil {
                trialStart = tx.purchaseDate.timeIntervalSince1970
            }
        }

        return StoreEntitlementSnapshot(
            fullPurchaseState: fullState,
            fullJWSRepresentation: fullJWS,
            fullOriginalTransactionID: fullOrigID,
            fullIsFamilyShared: fullFamilyShared,
            trialPurchaseDateEpochSeconds: trialStart
        )
    }

    func purchase(productID: String, appAccountToken: UUID?) async -> StorePurchaseOutcome {
        do {
            let products = try await Product.products(for: [productID])
            guard let product = products.first else {
                return .productUnavailable
            }

            var options: Set<Product.PurchaseOption> = []
            if let token = appAccountToken {
                options.insert(.appAccountToken(token))
            }

            let result = try await product.purchase(options: options)
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    let jws = verification.jwsRepresentation
                    let purchaseDate = transaction.purchaseDate.timeIntervalSince1970
                    let isFamilyShared = (transaction.ownershipType == .familyShared)
                    await transaction.finish()
                    return .verified(
                        productID: transaction.productID,
                        jwsRepresentation: jws,
                        purchaseDateEpochSeconds: purchaseDate,
                        isFamilyShared: isFamilyShared
                    )
                case .unverified:
                    Self.logger.warning("Purchase transaction failed verification; not finished.")
                    return .unverified
                }
            case .pending:
                return .pending
            case .userCancelled:
                return .userCancelled
            @unknown default:
                return .failed("unknown_purchase_result")
            }
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    func syncAppStore() async throws {
        try await AppStore.sync()
    }

    func observeTransactionUpdates(
        onVerifiedUpdate: @escaping @MainActor @Sendable () async -> Void
    ) -> Task<Void, Never> {
        Task.detached(priority: .utility) {
            for await result in StoreKit.Transaction.updates {
                switch result {
                case .verified(let transaction):
                    await transaction.finish()
                    await onVerifiedUpdate()
                case .unverified:
                    Self.logger.warning("Transaction.updates item failed verification; skipped without finish.")
                }
            }
        }
    }
}
