import CryptoKit
import Foundation
import SwiftData
import SwiftUI
import Testing
import UIKit
@testable import MoneyTracker

@Suite("Strato 3 Associations (A01-A15) & Wallet (W01-W11) — S-83w1")
@MainActor
struct BankAssociationVectorsTests {

    // MARK: - Shared Vectors Schema

    private struct VectorsFile: Decodable {
        struct AccountDTO: Decodable {
            let id: String
            let name: String
            let type: String
            let archived: Bool
        }
        struct ConnectionDTO: Decodable {
            let accountId: String
            let enabled: Bool
            let source: String
        }
        struct IdentifierDTO: Decodable, Equatable {
            let kind: String
            let suffix: String
        }
        struct ExpectResolveDTO: Decodable {
            let state: String
            let accountId: String?
            let locked: Bool?
            let consolidated: Bool?
            let eligibleForConfirmAll: Bool?
            let reason: String?
            let candidates: [String]?
            let scopeEmpty: Bool?
            let suggestLinkToSource: Bool?
            let inlineQuestionKind: String?
            let inlineQuestionSuffix: String?
            let inlineQuestionAccountId: String?
        }
        struct ExpectWalletPairDTO: Decodable {
            let paired: Bool
            let kind: String?
            let walletCardAutoVerified: Bool?
            let questionKind: String?
            let walletSuffix: String?
            let bankSuffix: String?
            let bankAccountId: String?
            let conflictOnBoth: Bool?
            let excludedFromConfirmAll: Bool?
        }
        struct StepDTO: Decodable {
            let op: String
            let draftAlias: String?
            let walletAlias: String?
            let bankAlias: String?
            let channel: String?
            let sourceId: String?
            let sourceLabel: String?
            let title: String?
            let body: String?
            let instrumentHint: String?
            let kind: String?
            let suffix: String?
            let accountId: String?
            let state: String?
            let enabled: Bool?
            let walletSourceId: String?
            let customLast4: String?
            let rememberIdentifier: Bool?
            let linkAccountToSource: Bool?
            let allowOverrideVerified: Bool?
            let accept: Bool?
            let at: Int64?
            let now: Int64?
            let expectStatus: String?
            let expectAmountCents: Int64?
            let expectAmountUpdated: Bool?
            let expectIdentifiers: [IdentifierDTO]?
            let expectState: String?
            let expectAccountIds: [String]?
            let expectKeptAlias: String?
            let expectKeptDisplayName: String?
            let expectWalletStatus: String?
            let expectWalletDuplicateOfAlias: String?
            let expect: ExpectResolveDTO?
            // Wallet pair check uses its own key or shared decode
            private enum CodingKeys: String, CodingKey {
                case op, draftAlias, walletAlias, bankAlias, channel, sourceId, sourceLabel, title, body
                case instrumentHint, kind, suffix, accountId, state, enabled, walletSourceId, customLast4
                case rememberIdentifier, linkAccountToSource, allowOverrideVerified, accept, at, now
                case expectStatus, expectAmountCents, expectAmountUpdated, expectIdentifiers, expectState
                case expectAccountIds, expectKeptAlias, expectKeptDisplayName, expectWalletStatus
                case expectWalletDuplicateOfAlias, expect
            }
            let expectPair: ExpectWalletPairDTO?

            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                op = try c.decode(String.self, forKey: .op)
                draftAlias = try c.decodeIfPresent(String.self, forKey: .draftAlias)
                walletAlias = try c.decodeIfPresent(String.self, forKey: .walletAlias)
                bankAlias = try c.decodeIfPresent(String.self, forKey: .bankAlias)
                channel = try c.decodeIfPresent(String.self, forKey: .channel)
                sourceId = try c.decodeIfPresent(String.self, forKey: .sourceId)
                sourceLabel = try c.decodeIfPresent(String.self, forKey: .sourceLabel)
                title = try c.decodeIfPresent(String.self, forKey: .title)
                body = try c.decodeIfPresent(String.self, forKey: .body)
                instrumentHint = try c.decodeIfPresent(String.self, forKey: .instrumentHint)
                kind = try c.decodeIfPresent(String.self, forKey: .kind)
                suffix = try c.decodeIfPresent(String.self, forKey: .suffix)
                accountId = try c.decodeIfPresent(String.self, forKey: .accountId)
                state = try c.decodeIfPresent(String.self, forKey: .state)
                enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled)
                walletSourceId = try c.decodeIfPresent(String.self, forKey: .walletSourceId)
                customLast4 = try c.decodeIfPresent(String.self, forKey: .customLast4)
                rememberIdentifier = try c.decodeIfPresent(Bool.self, forKey: .rememberIdentifier)
                linkAccountToSource = try c.decodeIfPresent(Bool.self, forKey: .linkAccountToSource)
                allowOverrideVerified = try c.decodeIfPresent(Bool.self, forKey: .allowOverrideVerified)
                accept = try c.decodeIfPresent(Bool.self, forKey: .accept)
                at = try c.decodeIfPresent(Int64.self, forKey: .at)
                now = try c.decodeIfPresent(Int64.self, forKey: .now)
                expectStatus = try c.decodeIfPresent(String.self, forKey: .expectStatus)
                expectAmountCents = try c.decodeIfPresent(Int64.self, forKey: .expectAmountCents)
                expectAmountUpdated = try c.decodeIfPresent(Bool.self, forKey: .expectAmountUpdated)
                expectIdentifiers = try c.decodeIfPresent([IdentifierDTO].self, forKey: .expectIdentifiers)
                expectState = try c.decodeIfPresent(String.self, forKey: .expectState)
                expectAccountIds = try c.decodeIfPresent([String].self, forKey: .expectAccountIds)
                expectKeptAlias = try c.decodeIfPresent(String.self, forKey: .expectKeptAlias)
                expectKeptDisplayName = try c.decodeIfPresent(String.self, forKey: .expectKeptDisplayName)
                expectWalletStatus = try c.decodeIfPresent(String.self, forKey: .expectWalletStatus)
                expectWalletDuplicateOfAlias = try c.decodeIfPresent(String.self, forKey: .expectWalletDuplicateOfAlias)
                if op == "checkWalletPair" {
                    expect = nil
                    expectPair = try c.decodeIfPresent(ExpectWalletPairDTO.self, forKey: .expect)
                } else {
                    expect = try c.decodeIfPresent(ExpectResolveDTO.self, forKey: .expect)
                    expectPair = nil
                }
            }
        }
        struct ScenarioDTO: Decodable {
            let id: String
            let description: String
            let accounts: [AccountDTO]
            let connections: [ConnectionDTO]
            let steps: [StepDTO]
        }

        let version: Int
        let scenarios: [ScenarioDTO]
    }

    private static func repoRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static func sha256(_ url: URL) throws -> String {
        let data = try Data(contentsOf: url)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Byte-for-Byte Vector Parity

    @Test("bank-association-vectors-v1.json is byte-for-byte identical between iOS and Android")
    func vectorsFileIdenticalAcrossPlatforms() throws {
        let root = Self.repoRoot()
        let iosFile = root.appendingPathComponent("MoneyTrackerTests/Fixtures/bank-association-vectors-v1.json")
        let androidFile = root.appendingPathComponent("03_CODICE/bucktrail-android/app/src/test/resources/bank-association-vectors-v1.json")
        let iosHash = try Self.sha256(iosFile)
        let androidHash = try Self.sha256(androidFile)
        #expect(iosHash == androidHash, "Shared association vectors diverged between iOS and Android")
    }

    // MARK: - Full Shared Vectors Execution (A01-A15, W01-W11)

    @Test("All shared association and Wallet scenarios (A01-A15, W01-W11) pass on iOS")
    func runAllSharedAssociationAndWalletVectors() async throws {
        let url = Self.repoRoot().appendingPathComponent("MoneyTrackerTests/Fixtures/bank-association-vectors-v1.json")
        let file = try JSONDecoder().decode(VectorsFile.self, from: Data(contentsOf: url))
        let expectedIds = (1...15).map { String(format: "A%02d", $0) } + (1...11).map { String(format: "W%02d", $0) }
        let actualIds = Set(file.scenarios.map(\.id))
        for required in expectedIds {
            #expect(actualIds.contains(required), "Missing required scenario \(required)")
        }

        for scenario in file.scenarios {
            try await executeScenario(scenario)
        }
    }

    private func executeScenario(_ scenario: VectorsFile.ScenarioDTO) async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("s83w-\(scenario.id)-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let memory = MemoryService(directoryURL: dir, scopeOverride: "test-\(scenario.id)", accessMode: .readWrite)
        let store = BankInboxStore(fileURL: dir.appendingPathComponent("bank-inbox-v1.json"), profilesProvider: { [] }, memoryService: memory)
        await store.setEnabled(true)

        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext

        var accounts: [Account] = []
        for dto in scenario.accounts {
            let type: AccountType = switch dto.type {
            case "contanti": .contanti
            case "carta": .carta
            case "risparmio": .risparmio
            default: .conto
            }
            let acc = Account(name: dto.name, type: type, initialBalance: 0)
            acc.id = try #require(UUID(uuidString: dto.id))
            acc.isArchived = dto.archived
            context.insert(acc)
            accounts.append(acc)
        }
        try context.save()

        for conn in scenario.connections {
            let accUUID = try #require(UUID(uuidString: conn.accountId))
            let ok = await store.saveConnection(BankNotificationConnection(enabled: conn.enabled, bank: conn.source), for: accUUID)
            #expect(ok, "[\(scenario.id)] saveConnection failed")
        }

        var draftIdsByAlias: [String: String] = [:]
        let activeDigitalIDs = Set(accounts.filter { !$0.isArchived && $0.accountType != .contanti }.map(\.id))

        for (stepIndex, step) in scenario.steps.enumerated() {
            let tag = "[\(scenario.id) step \(stepIndex) \(step.op)]"
            switch step.op {
            case "saveLink":
                let src = try #require(step.sourceId)
                let kind = try #require(step.kind.flatMap(BankAccountIdentifierKind.init(rawValue:)))
                let suffix = step.suffix ?? ""
                let accUUID = try #require(step.accountId.flatMap(UUID.init(uuidString:)))
                let at = step.at ?? 1733500000
                switch step.state ?? "verified" {
                case "verified":
                    let ok = await store.saveAccountLink(BankAccountLink(
                        id: UUID(), sourceId: src, kind: kind, suffix: suffix, accountId: accUUID,
                        label: nil, verified: true, enabled: step.enabled ?? true, updatedAtEpochSeconds: at
                    ))
                    #expect(ok, "\(tag) saveAccountLink verified failed")
                case "assumed":
                    let ok = await store.recordAssumedIdentifierLink(
                        sourceId: src, kind: kind, suffix: suffix, accountId: accUUID,
                        eventId: "seed|\(scenario.id)|\(stepIndex)", nowEpochSeconds: at
                    )
                    #expect(ok, "\(tag) recordAssumedIdentifierLink failed")
                default:
                    let ok = await store.saveAccountLink(BankAccountLink(
                        id: UUID(), sourceId: src, kind: kind, suffix: suffix, accountId: accUUID,
                        label: nil, verified: false, enabled: step.enabled ?? true, updatedAtEpochSeconds: at
                    ))
                    #expect(ok, "\(tag) saveAccountLink observed failed")
                }

            case "setWalletEnabled":
                let accUUID = try #require(step.accountId.flatMap(UUID.init(uuidString:)))
                let ok = await store.setWalletEnabled(
                    accountId: accUUID,
                    enabled: step.enabled ?? true,
                    walletSourceId: step.walletSourceId ?? BankAccountDirectory.appleWalletSourceId,
                    customLast4: step.customLast4,
                    nowEpochSeconds: step.at ?? 1733500000
                )
                #expect(ok, "\(tag) setWalletEnabled failed")

            case "ingest":
                let channel = BankNotificationChannel(rawValue: step.channel ?? "iosNotification") ?? .iosNotification
                let env = BankNotificationEnvelope(
                    channel: channel,
                    sourceId: try #require(step.sourceId),
                    sourceLabel: step.sourceLabel ?? step.sourceId ?? "",
                    title: step.title ?? "",
                    subtitle: "",
                    body: step.body ?? "",
                    postedAtEpochSeconds: step.at ?? 1733500000,
                    instrumentHint: step.instrumentHint
                )
                let draft = try #require(await store.ingest(envelope: env, appCurrency: "EUR", nowEpochSeconds: step.at ?? 1733500000, allowGenericSources: true), "\(tag) ingest returned nil")
                if let alias = step.draftAlias {
                    draftIdsByAlias[alias] = draft.id
                }
                if let expectedStatus = step.expectStatus {
                    #expect(draft.status.rawValue == expectedStatus, "\(tag) status mismatch")
                }
                if let expectedCents = step.expectAmountCents {
                    #expect(draft.amountCents == expectedCents, "\(tag) amountCents mismatch")
                } else if step.expectStatus == "incomplete" && step.expectAmountCents == nil && scenario.id == "W09" {
                    #expect(draft.amountCents == nil, "\(tag) expected nil amountCents")
                }
                if let expectedIds = step.expectIdentifiers {
                    let actual = (draft.accountEvidence?.local ?? []).map {
                        VectorsFile.IdentifierDTO(kind: $0.kind.rawValue, suffix: $0.suffix)
                    }
                    #expect(actual == expectedIds, "\(tag) identifiers mismatch: got \(actual)")
                }

            case "resolve":
                let alias = try #require(step.draftAlias)
                let draftId = try #require(draftIdsByAlias[alias])
                let snap = await store.currentSnapshot()
                let draft = try #require(snap.drafts.first(where: { $0.id == draftId }))
                let rules = BankDraftAccounts(accounts: accounts, snapshot: snap)
                let assoc = rules.resolveAssociation(draft, nowEpochSeconds: step.now ?? 1733500000)
                let exp = try #require(step.expect)
                #expect(assoc.state.rawValue == exp.state, "\(tag) state expected \(exp.state), got \(assoc.state.rawValue)")
                #expect(assoc.accountId?.uuidString == exp.accountId, "\(tag) accountId expected \(String(describing: exp.accountId)), got \(String(describing: assoc.accountId?.uuidString))")
                if let locked = exp.locked {
                    #expect(assoc.locked == locked, "\(tag) locked mismatch")
                }
                if let consolidated = exp.consolidated {
                    #expect(assoc.consolidated == consolidated, "\(tag) consolidated mismatch")
                }
                if let eligible = exp.eligibleForConfirmAll {
                    let actualEligible = !rules.isExcludedFromConfirmAll(draft, nowEpochSeconds: step.now ?? 1733500000)
                    #expect(actualEligible == eligible, "\(tag) eligibleForConfirmAll mismatch")
                }
                if let reason = exp.reason {
                    #expect(assoc.reason?.rawValue == reason, "\(tag) reason expected \(reason), got \(String(describing: assoc.reason?.rawValue))")
                }
                if let candidates = exp.candidates {
                    #expect(assoc.candidates.map(\.uuidString) == candidates, "\(tag) candidates mismatch")
                }
                if let scopeEmpty = exp.scopeEmpty {
                    #expect(assoc.scopeEmpty == scopeEmpty, "\(tag) scopeEmpty mismatch")
                }
                if let suggestLink = exp.suggestLinkToSource {
                    #expect(assoc.suggestLinkToSource == suggestLink, "\(tag) suggestLinkToSource mismatch")
                }
                if let qKind = exp.inlineQuestionKind {
                    #expect(qKind == "confirmIdentifier")
                    let q = try #require(assoc.inlineQuestion, "\(tag) expected inlineQuestion")
                    #expect(q.identifier.suffix == exp.inlineQuestionSuffix, "\(tag) question suffix mismatch")
                    #expect(q.accountId.uuidString == exp.inlineQuestionAccountId, "\(tag) question accountId mismatch")
                }

            case "confirm":
                let alias = try #require(step.draftAlias)
                let draftId = try #require(draftIdsByAlias[alias])
                let chosenId = try #require(step.accountId)
                let snap = await store.currentSnapshot()
                let draft = try #require(snap.drafts.first(where: { $0.id == draftId }))
                let rules = BankDraftAccounts(accounts: accounts, snapshot: snap)
                let assoc = rules.resolveAssociation(draft, nowEpochSeconds: step.at ?? 1733500000)
                let contradictedVerified = (step.allowOverrideVerified == true) && assoc.state == .verified && assoc.accountId?.uuidString != chosenId
                let reinforcedProbable = assoc.state == .probable && assoc.accountId?.uuidString == chosenId
                let contradictedProbable = assoc.state == .probable && assoc.accountId != nil && assoc.accountId?.uuidString != chosenId
                await store.markConfirmed(
                    draftId: draftId,
                    linkedTransactionId: UUID().uuidString,
                    accountId: chosenId,
                    rememberIdentifier: step.rememberIdentifier ?? false,
                    linkAccountToSource: step.linkAccountToSource ?? false,
                    contradictedVerifiedAccount: contradictedVerified,
                    reinforcedProbableAccount: reinforcedProbable,
                    contradictedProbableAccount: contradictedProbable,
                    expectedProbableAccountId: contradictedProbable ? assoc.accountId?.uuidString : nil,
                    nowEpochSeconds: step.at ?? 1733500000
                )

            case "answerInlineQuestion":
                let accept = step.accept ?? false
                let at = step.at ?? 1733500000
                let snap = await store.currentSnapshot()
                let rules = BankDraftAccounts(accounts: accounts, snapshot: snap)
                if let bankAlias = step.bankAlias, let walletAlias = step.draftAlias,
                   let wId = draftIdsByAlias[walletAlias], let bId = draftIdsByAlias[bankAlias],
                   let pair = rules.walletPairs().first(where: { $0.walletDraftId == wId && $0.bankDraftId == bId }),
                   let q = pair.deviceCardQuestion {
                    if accept {
                        let ok = await store.verifyIdentifierLink(
                            sourceId: q.walletSourceId, kind: .walletCard, suffix: q.walletSuffix,
                            accountId: q.bankAccountId, eventId: "w04|\(wId)|\(bId)", nowEpochSeconds: at
                        )
                        #expect(ok, "\(tag) W04 verifyIdentifierLink failed")
                    }
                } else if let alias = step.draftAlias, let draftId = draftIdsByAlias[alias],
                          let draft = snap.drafts.first(where: { $0.id == draftId }),
                          let q = rules.resolveAssociation(draft, nowEpochSeconds: at).inlineQuestion {
                    if accept {
                        let ok = await store.verifyIdentifierLink(
                            sourceId: draft.sourceId, kind: q.identifier.kind, suffix: q.identifier.suffix,
                            accountId: q.accountId, eventId: "a05|\(draftId)", nowEpochSeconds: at
                        )
                        #expect(ok, "\(tag) A05 verifyIdentifierLink failed")
                    }
                }

            case "checkWalletPair":
                let wId = try #require(step.walletAlias.flatMap { draftIdsByAlias[$0] })
                let bId = try #require(step.bankAlias.flatMap { draftIdsByAlias[$0] })
                let now = step.now ?? 1733500000
                let pairs = await store.reconcileWalletPairs(activeAccountIDs: activeDigitalIDs, nowEpochSeconds: now)
                let pair = pairs.first(where: { $0.walletDraftId == wId && $0.bankDraftId == bId })
                let exp = try #require(step.expectPair)
                #expect((pair != nil) == exp.paired, "\(tag) paired mismatch")
                if let pair {
                    if let kind = exp.kind {
                        #expect(pair.kind.rawValue == kind, "\(tag) pair kind mismatch")
                    }
                    if let autoVerified = exp.walletCardAutoVerified {
                        #expect((pair.autoVerifyWalletSuffix != nil) == autoVerified, "\(tag) autoVerify mismatch")
                    }
                    if let qKind = exp.questionKind {
                        #expect(qKind == "linkDeviceCard")
                        let q = try #require(pair.deviceCardQuestion, "\(tag) expected deviceCardQuestion")
                        #expect(q.walletSuffix == exp.walletSuffix)
                        #expect(q.bankSuffix == exp.bankSuffix)
                        #expect(q.bankAccountId.uuidString == exp.bankAccountId)
                    }
                    if let conflict = exp.conflictOnBoth {
                        #expect(pair.conflictOnBoth == conflict, "\(tag) conflictOnBoth mismatch")
                    }
                    if let excluded = exp.excludedFromConfirmAll {
                        let snap = await store.currentSnapshot()
                        let rules = BankDraftAccounts(accounts: accounts, snapshot: snap)
                        let wDraft = try #require(snap.drafts.first(where: { $0.id == wId }))
                        let bDraft = try #require(snap.drafts.first(where: { $0.id == bId }))
                        #expect(rules.isExcludedFromConfirmAll(wDraft, nowEpochSeconds: now) == excluded)
                        #expect(rules.isExcludedFromConfirmAll(bDraft, nowEpochSeconds: now) == excluded)
                    }
                }

            case "keepOneWalletPair":
                let wId = try #require(step.walletAlias.flatMap { draftIdsByAlias[$0] })
                let bId = try #require(step.bankAlias.flatMap { draftIdsByAlias[$0] })
                let kept = try #require(await store.keepOneWalletPair(walletDraftId: wId, bankDraftId: bId, nowEpochSeconds: step.at ?? 1733500000), "\(tag) keepOne returned nil")
                if let expKeptAlias = step.expectKeptAlias {
                    #expect(kept.id == draftIdsByAlias[expKeptAlias])
                }
                if let expName = step.expectKeptDisplayName {
                    #expect(kept.displayName == expName, "\(tag) inherited displayName mismatch: got \(kept.displayName)")
                    #expect(kept.merchantInheritedFromWallet == true)
                }
                let snap = await store.currentSnapshot()
                let walletDraft = try #require(snap.drafts.first(where: { $0.id == wId }))
                if let expWStatus = step.expectWalletStatus {
                    #expect(walletDraft.status.rawValue == expWStatus)
                }
                if let expDupAlias = step.expectWalletDuplicateOfAlias {
                    #expect(walletDraft.duplicateOfId == draftIdsByAlias[expDupAlias])
                }

            case "checkMemoryLink":
                let src = try #require(step.sourceId)
                let kind = try #require(step.kind.flatMap(BankAccountIdentifierKind.init(rawValue:)))
                let suffix = step.suffix ?? ""
                let accUUID = try #require(step.accountId.flatMap(UUID.init(uuidString:)))
                let actualState = await store.accountLinkState(sourceId: src, kind: kind, suffix: suffix, accountId: accUUID)
                let expected = step.expectState ?? "none"
                if expected == "none" {
                    #expect(actualState == nil, "\(tag) expected no link, got \(String(describing: actualState))")
                } else {
                    #expect(actualState?.rawValue == expected, "\(tag) expected link state \(expected), got \(String(describing: actualState?.rawValue))")
                }

            case "checkScope":
                let src = try #require(step.sourceId)
                let snap = await store.currentSnapshot()
                let rules = BankDraftAccounts(accounts: accounts, snapshot: snap)
                let scopeIds = Set(rules.scopeAccountIDs(for: src).map(\.uuidString))
                let expected = Set(step.expectAccountIds ?? [])
                #expect(scopeIds == expected, "\(tag) scope mismatch: got \(scopeIds), expected \(expected)")

            case "checkDraft":
                let alias = try #require(step.draftAlias)
                let draftId = try #require(draftIdsByAlias[alias])
                let snap = await store.currentSnapshot()
                let draft = try #require(snap.drafts.first(where: { $0.id == draftId }))
                if let expStatus = step.expectStatus {
                    #expect(draft.status.rawValue == expStatus, "\(tag) draft status mismatch")
                }
                if let expCents = step.expectAmountCents {
                    #expect(draft.amountCents == expCents, "\(tag) draft amountCents mismatch")
                }
                if let expUpdated = step.expectAmountUpdated {
                    #expect((draft.amountUpdated == true) == expUpdated, "\(tag) amountUpdated mismatch")
                }

            default:
                Issue.record("Unknown step op: \(step.op)")
            }
        }
    }

    // MARK: - Additional Unit Coverage (§27.3, §27.4, §27.5, i18n)

    @Test("RegisterWalletTransactionIntent zero/empty amount helper and Wallet instrumentHint parsing")
    func walletIntentHelpers() {
        #expect(RegisterWalletTransactionIntent.isZeroOrEmptyAmount(""))
        #expect(RegisterWalletTransactionIntent.isZeroOrEmptyAmount("0"))
        #expect(RegisterWalletTransactionIntent.isZeroOrEmptyAmount("0,00 €"))
        #expect(RegisterWalletTransactionIntent.isZeroOrEmptyAmount("0.00 EUR"))
        #expect(!RegisterWalletTransactionIntent.isZeroOrEmptyAmount("5,00 €"))

        #expect(BankAccountDirectory.walletIdentifier(from: "UniCredit ••1234") == BankOwnedIdentifier(kind: .walletCard, suffix: "1234"))
        #expect(BankAccountDirectory.walletIdentifier(from: "Revolut") == BankOwnedIdentifier(kind: .alias, suffix: "REVOLUT"))
        #expect(BankAccountDirectory.walletIdentifier(from: "IT60X0542811101000000123456") == nil)
    }

    @Test("Wallet drafts never participate in transfer counterpart matching (§27.4)")
    func walletExcludedFromTransfers() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("s83w-tr-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let store = BankInboxStore(fileURL: dir.appendingPathComponent("inbox.json"), profilesProvider: { [] })
        let a = Account(name: "UniCredit", type: .conto, initialBalance: 0)
        let b = Account(name: "Revolut", type: .conto, initialBalance: 0)
        let now: Int64 = 1733500000
        let w = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosWallet, sourceId: "wallet", sourceLabel: "Apple Wallet",
                title: "Apple Pay", subtitle: "", body: "Pagamento 100,00 EUR presso Revolut",
                postedAtEpochSeconds: now, instrumentHint: "UniCredit ••1234"
            ),
            nowEpochSeconds: now, allowGenericSources: true
        ))
        let rules = BankDraftAccounts(accounts: [a, b], snapshot: await store.currentSnapshot())
        #expect(rules.counterpart(for: w) == nil)
    }

    @Test("All 35 new S-83w1 localization keys exist and are non-empty across all 7 iOS languages")
    func newLocalizationKeysPresentInAll7Languages() throws {
        let languages = ["it", "en", "de", "es", "fr", "ja", "zh-Hans"]
        let keys = [
            "bank_accounts_wallet_card", "bank_accounts_wallet_alias", "bank_accounts_assumed",
            "bank_notif_probable_badge", "bank_notif_probable_progress", "bank_notif_probable_unique_source",
            "bank_notif_probable_wallet_assumed", "bank_notif_probable_observed", "bank_notif_inline_card_question",
            "bank_notif_inline_alias_question", "bank_notif_inline_yes_remember", "bank_notif_inline_change_account",
            "bank_notif_confirm_all_excluded", "bank_notif_other_account", "bank_notif_link_account_to_source",
            "bank_notif_remember_card_suffix", "bank_notif_remember_alias", "bank_notif_amount_updated",
            "bank_wallet_toggle_title", "bank_wallet_toggle_hint", "bank_wallet_linked_digits",
            "bank_wallet_custom_last4", "bank_wallet_pair_excluded_banner", "bank_wallet_pair_title",
            "bank_wallet_pair_possible_title", "bank_wallet_pair_keep_badge", "bank_wallet_pair_merchant_inherited",
            "bank_wallet_pair_dup_subtitle", "bank_wallet_pair_dup_verified_subtitle", "bank_wallet_pair_keep_one",
            "bank_wallet_pair_separate", "bank_wallet_device_question", "bank_wallet_device_yes_keep",
            "bank_wallet_device_no", "bank_wallet_pair_conflict"
        ]
        let root = Self.repoRoot().appendingPathComponent("MoneyTracker")
        for lang in languages {
            let url = root.appendingPathComponent("\(lang).lproj/Localizable.strings")
            let dict = try #require(NSDictionary(contentsOf: url) as? [String: String], "Cannot parse \(lang)")
            for key in keys {
                let value = dict[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                #expect(!value.isEmpty, "Missing or empty key '\(key)' in \(lang).lproj")
            }
        }
    }

    @Test("Renders BankInboxSheet inline question and Wallet+bank cards in light and dark modes")
    func renderInlineQuestionAndWalletPairSnapshots() async throws {
        let shouldWrite = ProcessInfo.processInfo.environment["S83W_CAPTURE_SCREENSHOTS"] == "1"
        let outDir = Self.repoRoot().appendingPathComponent(".cantiere/tmp/s83w")
        if shouldWrite {
            try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        }

        let schema = Schema(versionedSchema: SchemaV4.self)
        let now: Int64 = Int64(Date().timeIntervalSince1970)

        // 1. Domanda in linea (A05) + probabile (A01)
        do {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("s83w-snap-inline-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: dir) }
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let memory = MemoryService(directoryURL: dir, scopeOverride: "snap-inline", accessMode: .readWrite)
            let store = BankInboxStore(fileURL: dir.appendingPathComponent("inbox.json"), profilesProvider: { [] }, memoryService: memory)
            await store.setEnabled(true)

            let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
            let fineco = Account(name: "Conto Fineco", type: .conto, initialBalance: 1200)
            let n26 = Account(name: "Conto N26", type: .conto, initialBalance: 450)
            container.mainContext.insert(fineco)
            container.mainContext.insert(n26)
            try container.mainContext.save()

            _ = await store.saveConnection(BankNotificationConnection(enabled: true, bank: "com.fineco"), for: fineco.id)
            _ = await store.saveConnection(BankNotificationConnection(enabled: true, bank: "com.n26"), for: n26.id)
            _ = await store.ingest(
                envelope: BankNotificationEnvelope(
                    channel: .iosNotification, sourceId: "com.fineco", sourceLabel: "Fineco",
                    title: "Pagamento carta", subtitle: "",
                    body: "Pagamento carta ***2813 di 9,60 EUR presso PEPCO",
                    postedAtEpochSeconds: now - 300
                ),
                appCurrency: "EUR", nowEpochSeconds: now, allowGenericSources: true
            )
            _ = await store.ingest(
                envelope: BankNotificationEnvelope(
                    channel: .iosNotification, sourceId: "com.n26", sourceLabel: "N26",
                    title: "Pagamento", subtitle: "",
                    body: "Pagamento di 12,50 EUR presso LIDL",
                    postedAtEpochSeconds: now - 900
                ),
                appCurrency: "EUR", nowEpochSeconds: now, allowGenericSources: true
            )
            let vm = BankInboxViewModel(store: store)
            await vm.reload()

            let lightPNG = try await captureView(
                BankInboxSheet(viewModel: vm).modelContainer(container).environment(\.locale, Locale(identifier: "it_IT")),
                style: .light
            )
            let darkPNG = try await captureView(
                BankInboxSheet(viewModel: vm).modelContainer(container).environment(\.locale, Locale(identifier: "it_IT")),
                style: .dark
            )
            #expect(lightPNG.count > 1000)
            #expect(darkPNG.count > 1000)
            if shouldWrite {
                try lightPNG.write(to: outDir.appendingPathComponent("domanda-in-linea-light.png"))
                try darkPNG.write(to: outDir.appendingPathComponent("domanda-in-linea-dark.png"))
            }
        }

        // 2. Scheda Wallet + banca (W03+W08 e W04)
        do {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("s83w-snap-wallet-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: dir) }
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let memory = MemoryService(directoryURL: dir, scopeOverride: "snap-wallet", accessMode: .readWrite)
            let store = BankInboxStore(fileURL: dir.appendingPathComponent("inbox.json"), profilesProvider: { [] }, memoryService: memory)
            await store.setEnabled(true)

            let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
            let unicredit = Account(name: "Conto UniCredit", type: .conto, initialBalance: 2400)
            let fineco = Account(name: "Conto Fineco", type: .conto, initialBalance: 1200)
            container.mainContext.insert(unicredit)
            container.mainContext.insert(fineco)
            try container.mainContext.save()

            _ = await store.saveConnection(BankNotificationConnection(enabled: true, bank: "com.unicredit"), for: unicredit.id)
            _ = await store.saveConnection(BankNotificationConnection(enabled: true, bank: "com.fineco"), for: fineco.id)
            _ = await store.saveAccountLink(BankAccountLink(
                id: UUID(), sourceId: "com.unicredit", kind: .card, suffix: "1234", accountId: unicredit.id,
                label: nil, verified: true, enabled: true, updatedAtEpochSeconds: now - 86_400
            ))
            _ = await store.saveAccountLink(BankAccountLink(
                id: UUID(), sourceId: "com.fineco", kind: .card, suffix: "2813", accountId: fineco.id,
                label: nil, verified: true, enabled: true, updatedAtEpochSeconds: now - 86_400
            ))
            _ = await store.setWalletEnabled(accountId: unicredit.id, enabled: true, nowEpochSeconds: now - 86_000)

            // Coppia 1: W03 + W08 (banca senza esercente, Wallet con Pizzeria Da Ciro)
            _ = await store.ingest(
                envelope: BankNotificationEnvelope(
                    channel: .iosWallet, sourceId: "wallet", sourceLabel: "Apple Wallet",
                    title: "Apple Pay", subtitle: "",
                    body: "Pagamento 18,50 EUR presso Pizzeria Da Ciro",
                    postedAtEpochSeconds: now - 400, instrumentHint: "UniCredit ••1234"
                ),
                appCurrency: "EUR", nowEpochSeconds: now, allowGenericSources: true
            )
            _ = await store.ingest(
                envelope: BankNotificationEnvelope(
                    channel: .iosNotification, sourceId: "com.unicredit", sourceLabel: "UniCredit",
                    title: "Pagamento carta", subtitle: "",
                    body: "Pagamento carta ***1234 di 18,50 EUR",
                    postedAtEpochSeconds: now - 340
                ),
                appCurrency: "EUR", nowEpochSeconds: now, allowGenericSources: true
            )
            // Coppia 2: W04 (suffisso dispositivo Wallet 9876 != carta fisica Fineco 2813)
            _ = await store.ingest(
                envelope: BankNotificationEnvelope(
                    channel: .iosWallet, sourceId: "wallet", sourceLabel: "Apple Wallet",
                    title: "Apple Pay", subtitle: "",
                    body: "Pagamento 24,90 EUR presso Bar Centrale",
                    postedAtEpochSeconds: now - 1200, instrumentHint: "Fineco ••9876"
                ),
                appCurrency: "EUR", nowEpochSeconds: now, allowGenericSources: true
            )
            _ = await store.ingest(
                envelope: BankNotificationEnvelope(
                    channel: .iosNotification, sourceId: "com.fineco", sourceLabel: "Fineco",
                    title: "Pagamento carta", subtitle: "",
                    body: "Pagamento carta ***2813 di 24,90 EUR presso BAR CENTRALE",
                    postedAtEpochSeconds: now - 1140
                ),
                appCurrency: "EUR", nowEpochSeconds: now, allowGenericSources: true
            )
            _ = await store.reconcileWalletPairs(activeAccountIDs: [unicredit.id, fineco.id], nowEpochSeconds: now)
            let vm = BankInboxViewModel(store: store)
            await vm.reload()

            let lightPNG = try await captureView(
                BankInboxSheet(viewModel: vm).modelContainer(container).environment(\.locale, Locale(identifier: "it_IT")),
                style: .light
            )
            let darkPNG = try await captureView(
                BankInboxSheet(viewModel: vm).modelContainer(container).environment(\.locale, Locale(identifier: "it_IT")),
                style: .dark
            )
            #expect(lightPNG.count > 1000)
            #expect(darkPNG.count > 1000)
            if shouldWrite {
                try lightPNG.write(to: outDir.appendingPathComponent("wallet-banca-light.png"))
                try darkPNG.write(to: outDir.appendingPathComponent("wallet-banca-dark.png"))
            }
        }
    }

    private func captureView<V: View>(_ view: V, style: UIUserInterfaceStyle) async throws -> Data {
        let size = CGSize(width: 390, height: 844)
        let host = UIHostingController(rootView: view)
        host.overrideUserInterfaceStyle = style
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first
        let window: UIWindow
        if let scene {
            window = UIWindow(windowScene: scene)
            window.frame = CGRect(origin: .zero, size: size)
        } else {
            window = UIWindow(frame: CGRect(origin: .zero, size: size))
        }
        window.overrideUserInterfaceStyle = style
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.frame = window.bounds
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(350))
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            if !window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) {
                window.layer.render(in: ctx.cgContext)
            }
        }
        window.isHidden = true
        window.rootViewController = nil
        return try #require(image.pngData())
    }
}
