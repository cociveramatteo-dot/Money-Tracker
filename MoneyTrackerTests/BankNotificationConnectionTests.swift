import Foundation
import Testing
@testable import MoneyTracker

struct BankNotificationConnectionTests {
    @Test func receiptMustComeFromBankAutomationAndSurvivesGlobalSwitch() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("inbox.json")
        let store = BankInboxStore(fileURL: file, profilesProvider: { [] })
        let otherProcess = BankInboxStore(fileURL: file, profilesProvider: { [] })
        let first = UUID()
        let second = UUID()
        let connection = BankNotificationConnection(enabled: true, bank: "UniCredit")

        #expect(!(await store.saveConnection(connection, for: first)))
        #expect(await store.currentSnapshot().connectionStatus(connection) == .off)
        #expect(await store.currentSnapshot().connection(for: first, legacyEnabled: true).enabled)
        await store.setEnabled(true)
        #expect(!(await store.saveConnection(.init(enabled: true, bank: " "), for: first)))
        #expect(!(await store.saveConnection(.init(enabled: true, bank: "IT60X0542811101000000123456"), for: first)))
        async let savedFirst = store.saveConnection(connection, for: first)
        async let savedSecond = otherProcess.saveConnection(connection, for: second)
        let saved = await (savedFirst, savedSecond)
        #expect(saved.0 && saved.1)
        #expect(await store.reloadFromDisk().connectionStatus(for: first) == .waiting)
        #expect(await store.currentSnapshot().connectionStatus(for: second) == .waiting)

        _ = await store.ingest(envelope: notice("UniCredit"), allowGenericSources: true)
        _ = await store.ingest(envelope: notice("Fineco"), requiresEnabled: true, fromAutomation: true, allowGenericSources: true)
        _ = await store.ingest(envelope: notice("UniCredit", channel: .iosSms), requiresEnabled: true, fromAutomation: true, allowGenericSources: true)
        _ = await store.ingest(envelope: notice("Banca"), requiresEnabled: true, fromAutomation: true, allowGenericSources: true)
        #expect(await otherProcess.reloadFromDisk().automaticNotificationSources == ["fineco"])
        #expect(await otherProcess.currentSnapshot().connectionStatus(for: first) == .waiting)

        _ = await otherProcess.ingest(envelope: notice("UNICREDIT"), requiresEnabled: true, fromAutomation: true, allowGenericSources: true)
        #expect(await store.reloadFromDisk().connectionStatus(for: first) == .connected)
        #expect(await store.currentSnapshot().connectionStatus(for: second) == .connected)

        await store.setEnabled(false, clearDraftsOnDisable: true)
        #expect(!(await otherProcess.saveConnection(.init(), for: first)))
        _ = await otherProcess.ingest(envelope: notice("Isybank"), requiresEnabled: true, fromAutomation: true, allowGenericSources: true)
        let disabled = await store.reloadFromDisk()
        #expect(disabled.connection(for: first) == connection)
        #expect(disabled.connectionStatus(for: first) == .off)
        #expect(disabled.automaticNotificationSources?.contains("isybank") == false)
        await otherProcess.setEnabled(true)
        #expect(await store.reloadFromDisk().connectionStatus(for: first) == .connected)

        let rule = BankAccountLink(id: UUID(), sourceId: "unicredit", kind: .card, suffix: "2813",
                                   accountId: first, label: nil, verified: true, enabled: true, updatedAtEpochSeconds: 0)
        #expect(await store.saveAccountLink(rule, requiresEnabled: true))
        #expect(await store.saveConnection(.init(enabled: false, bank: connection.bank), for: first))
        let unlinked = await otherProcess.reloadFromDisk()
        #expect(unlinked.connectionStatus(for: first) == .off)
        #expect(unlinked.connectionStatus(for: second) == .connected)
        #expect(unlinked.accountLinks?.count == 1)
        #expect(unlinked.activeAccountLinks.isEmpty)
    }

    @Test func disabledConnectionRejectsActiveUpdatesAndRestoresVerifiedRulesWhenEnabled() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = BankInboxStore(fileURL: folder.appendingPathComponent("inbox.json"), profilesProvider: { [] })
        let accountID = UUID()
        let on = BankNotificationConnection(enabled: true, bank: "Fineco")
        let off = BankNotificationConnection(enabled: false, bank: "Fineco")
        let verified = BankAccountLink(id: UUID(), sourceId: "fineco", kind: .card, suffix: "2813",
                                       accountId: accountID, label: nil, verified: true, enabled: true,
                                       updatedAtEpochSeconds: 0)
        var new = verified
        new.id = UUID()
        new.suffix = "1234"

        await store.setEnabled(true)
        #expect(await store.saveConnection(on, for: accountID, links: [verified]))
        #expect(await store.saveConnection(off, for: accountID))
        #expect(!(await store.saveAccountLink(new, requiresEnabled: true)))
        #expect(!(await store.saveConnection(off, for: accountID, links: [new])))
        let disabled = await store.reloadFromDisk()
        #expect(disabled.accountLinks == [verified])
        #expect(disabled.activeAccountLinks.isEmpty)
        #expect(await store.saveConnection(on, for: accountID))
        #expect(await store.reloadFromDisk().activeAccountLinks == [verified])
    }

    @MainActor
    @Test func clearAllRemovesLegacyFlagsWithoutRemovingOtherPreferences() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: folder)
        }
        let store = BankInboxStore(fileURL: folder.appendingPathComponent("inbox.json"), profilesProvider: { [] })
        let id = UUID()
        AccountNotificationLinkStore.setLinked(true, for: id, defaults: defaults)
        defaults.set(true, forKey: "unrelated")
        await store.setEnabled(true)
        #expect(await store.saveConnection(.init(), for: id))
        await store.clearAll(legacyDefaultsSuite: suite)
        await store.setEnabled(true)
        let reset = await store.reloadFromDisk()
        #expect(reset.accountConnections?.isEmpty != false)
        #expect(!reset.connection(for: id, legacyEnabled: AccountNotificationLinkStore.isLinked(accountId: id, defaults: defaults)).enabled)
        #expect(defaults.bool(forKey: "unrelated"))
    }

    private func notice(_ name: String, channel: BankNotificationChannel = .iosNotification) -> BankNotificationEnvelope {
        BankNotificationEnvelope(channel: channel, sourceId: name, sourceLabel: name, title: "", subtitle: "",
                                 body: "Pagamento di 4,50 € carta ***2813 presso BAR TEST",
                                 postedAtEpochSeconds: Int64(Date().timeIntervalSince1970))
    }
}
