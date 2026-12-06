import Foundation
import Testing
@testable import MoneyTracker

@MainActor
struct BankAccountFormAndCatalogTests {
    private struct SaveVector: Decodable {
        let id: String
        let hasBankControls: Bool
        let hasDraftLinks: Bool
        let receptionEnabled: Bool
        let connectionEnabled: Bool
        let blocksSave: Bool
    }

    @Test func pendingLinksBlockSaveAndShowHintTogether() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/bank-draft-save-vectors.json")
        let data = try Data(contentsOf: url)
        let androidURL = url.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("03_CODICE/bucktrail-android/app/src/test/resources/bank-draft-save-vectors.json")
        let androidData = try Data(contentsOf: androidURL)
        #expect(data == androidData)

        let vectors = try JSONDecoder().decode([SaveVector].self, from: data)
        for vector in vectors {
            #expect(AddAccountView.bankDraftsBlockSave(
                hasBankControls: vector.hasBankControls,
                hasDraftLinks: vector.hasDraftLinks,
                receptionEnabled: vector.receptionEnabled,
                connectionEnabled: vector.connectionEnabled
            ) == vector.blocksSave, "\(vector.id)")
        }
    }

    @Test func catalogConflictUsesResolvedConnectionAndKeepsVerifiedLegacyLinks() {
        let currentID = UUID()
        let otherID = UUID()
        let current = BankAccountLink(id: UUID(), sourceId: "fineco", kind: .card, suffix: "2813",
                                      accountId: currentID, label: nil, verified: true, enabled: true,
                                      updatedAtEpochSeconds: 0)
        var other = current
        other.id = UUID()
        other.accountId = otherID
        let links = [current, other]

        func conflicts(_ snapshot: BankInboxSnapshot, legacyEnabled: Bool) -> Bool {
            BankAccountLinkDetail.isInConflict(current, links: links, activeAccounts: [currentID, otherID],
                                               snapshot: snapshot, legacyEnabled: { $0 == otherID && legacyEnabled })
        }

        // A pending update can be verified in the catalog before it exists in the snapshot.
        let pending = BankInboxSnapshot(enabled: true, accountLinks: [current])
        #expect(!conflicts(pending, legacyEnabled: false))
        #expect(conflicts(pending, legacyEnabled: true))

        var saved = BankInboxSnapshot(enabled: true, accountLinks: links)
        #expect(conflicts(saved, legacyEnabled: false))
        saved.accountConnections = [otherID.uuidString: .init(enabled: false)]
        #expect(!conflicts(saved, legacyEnabled: true))

        saved.suspendedAccountRules = [current.id]
        #expect(conflicts(saved, legacyEnabled: false))
    }
}
