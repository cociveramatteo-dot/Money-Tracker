import Foundation
import Testing
@testable import MoneyTracker

@Suite("Gestione memoria dalle impostazioni S-83u1")
struct MemoryPanelTests {
    @Test func revokeRestoreAndResetStayInTheActiveScope() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let service = MemoryService(directoryURL: directory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let now = Int64(Date().timeIntervalSince1970) - 60
        #expect(await service.correctTitle(counterpartyKey: "Supermercato", title: "Spesa", eventId: "original", at: now))
        #expect(await service.correctTransferPair(debitAccountId: "a", creditAccountId: "b", eventId: "transfer", at: now))
        let initial = await service.panelSnapshot()
        #expect(initial.available && initial.bytes > 0)
        let entry = try #require(initial.entries.first { $0.kind == .names })
        #expect(!(await service.panelDelete(entry, scope: "wrong-scope")))
        #expect(await service.panelDelete(entry, scope: initial.scope))
        let absent = await service.suggestTitle(counterpartyKey: "Supermercato", now: now)
        #expect(absent.topTitle == nil)
        let removed = try #require(await service.panelSnapshot().entries.first { $0.id == entry.id })
        #expect(removed.deletedAt != nil)
        #expect(await service.panelRestore(removed, scope: initial.scope))
        let restored = await service.panelSnapshot()
        #expect(restored.entries.count == 2 && restored.entries.allSatisfy { $0.deletedAt == nil })

        await service.switchAccount(userId: "another")
        #expect(!(await service.panelForgetAll(scope: initial.scope)))
        #expect(await service.panelSnapshot().entries.isEmpty)
        await service.switchAccount(userId: nil)
        #expect(await service.panelSnapshot().entries.count == 2)
        #expect(await service.panelForgetAll(scope: initial.scope))
        #expect(await service.panelSnapshot().entries.isEmpty)
        await service.close()
    }

    @Test func restoringAnAssumedWalletCardKeepsItsStatus() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let service = MemoryService(directoryURL: directory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let now = Int64(Date().timeIntervalSince1970) - 60
        #expect(await service.recordAssumedAccount(sourceKey: "wallet", kind: .walletCard, suffix: "1234",
                                                  accountId: UUID().uuidString, eventId: "wallet", at: now))
        let initial = await service.panelSnapshot()
        let card = try #require(initial.entries.first)
        #expect(card.state == "assumed")
        #expect(await service.panelDelete(card, scope: initial.scope))
        let removed = try #require(await service.panelSnapshot().entries.first)
        #expect(await service.panelRestore(removed, scope: initial.scope))
        #expect(await service.panelSnapshot().entries.first?.state == "assumed")
        await service.close()
    }

    @Test func removesFormatsAndIgnoreRulesAndRestoresOriginalCounts() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let service = MemoryService(directoryURL: directory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let now = Int64(Date().timeIntervalSince1970) - 60
        let signature = "wise|aggiornamenti|solo uno scheletro"
        #expect(await service.recordIgnoreSignature(sourceKey: "wise", signature: signature, at: now))
        let hit = BankIgnoreHit(id: "hit", scope: MemoryScope.localScope, source: "wise", signature: signature, at: now)
        #expect(await service.recordBankIgnoreHits([hit], scope: MemoryScope.localScope))
        for title in ["pagamento", "addebito"] {
            #expect(await service.upsertFormatTemplate(sourceKey: "wise", titleKey: title, spec: "{}", state: "provisional",
                                                       confirmations: 1, corrections: 0, lastAppliedAt: nil, createdAt: now) != nil)
        }

        let snapshot = await service.panelSnapshot()
        let formats = try #require(snapshot.entries.first { $0.kind == .formats })
        let ignored = try #require(snapshot.entries.first { $0.kind == .ignored })
        #expect(formats.confirmations == 2)
        #expect(ignored.confirmations == 1 && ignored.label == "aggiornamenti")
        #expect(await service.panelDelete(formats, scope: snapshot.scope))
        #expect(await service.panelDelete(ignored, scope: snapshot.scope))
        #expect(await service.loadFormatTemplates(sourceKey: "wise").isEmpty)
        #expect(!(await service.isIgnoredSignature(sourceKey: "wise", signature: signature)))
        await service.switchAccount(userId: "another")
        await service.switchAccount(userId: nil)
        let deleted = await service.panelSnapshot().entries
        #expect(deleted.count == 2 && deleted.allSatisfy { $0.deletedAt != nil })
        for entry in deleted {
            #expect(await service.panelRestore(entry, scope: snapshot.scope))
        }
        #expect(await service.loadFormatTemplates(sourceKey: "wise").count == 2)
        #expect(await service.ignoreHits(sourceKey: "wise", signature: signature) == 1)
        await service.close()
    }
}
