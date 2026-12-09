import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@Suite("Strato 4 Transfer Pairing Vectors (T01-T22 + §28.3/§28.6) — S-83g1")
@MainActor
struct BankTransferVectorsTests {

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
        struct ExpectDTO: Decodable {
            let paired: Bool?
            let tier: String?
            let state: String?
            let reason: String?
            let feeCents: Int64?
            let debitAccountId: String?
            let creditAccountId: String?
            let excludedFromConfirmAll: Bool?
            let ok: Bool?
            let transferLegCount: Int?
            let sameGroupId: Bool?
            let usesReferenceGroupId: Bool?
            let feeExpenseCount: Int?
            let feeAmountCents: Int64?
            let debitDraftStatus: String?
            let creditDraftStatus: String?
            let pairState: String?
            let matched: Bool?
            let txAlias: String?
            let canConvert: Bool?
            let originalDeleted: Bool?
            let originalRestored: Bool?
            let draftStatus: String?
            let totalTransactionCount: Int?
            let kind: String?
            let targetAccountId: String?
        }
        struct StepDTO: Decodable {
            let op: String
            let name: String?
            let counterparty: String?
            let personId: String?
            let personName: String?
            let debitAccountId: String?
            let creditAccountId: String?
            let sourceId: String?
            let sourceLabel: String?
            let kind: String?
            let suffix: String?
            let accountId: String?
            let txAlias: String?
            let direction: String?
            let amountCents: Int64?
            let isTransfer: Bool?
            let transferGroupId: String?
            let isSplit: Bool?
            let isRecurring: Bool?
            let hasAttachments: Bool?
            let modifiedRemotely: Bool?
            let draftAlias: String?
            let debitAlias: String?
            let creditAlias: String?
            let anchorAlias: String?
            let channel: String?
            let title: String?
            let body: String?
            let instrumentHint: String?
            let transferAmountCents: Int64?
            let recordFeeAsExpense: Bool?
            let at: Int64?
            let now: Int64?
            let expectActivePairCount: Int?
            let expectAmbiguousCount: Int?
            let expectCandidateAliases: [String]?
            let expectSuggestsOwnTransfer: Bool?
            let expectPairCount: Int?
            let expectSurvivingDraftAlias: String?
            let expectSurvivingPairIdNil: Bool?
            let expect: ExpectDTO?
        }
        struct ScenarioDTO: Decodable {
            let id: String
            let description: String
            let appCurrency: String?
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

    private static func iosVectorURL() -> URL {
        repoRoot().appendingPathComponent("MoneyTrackerTests/Fixtures/bank-transfer-vectors-v1.json")
    }

    private static func androidVectorURL() -> URL {
        repoRoot().appendingPathComponent("03_CODICE/bucktrail-android/app/src/test/resources/bank-transfer-vectors-v1.json")
    }

    @Test("Vettori condivisi bank-transfer-vectors-v1.json sono identici byte-per-byte tra iOS e Android")
    func sharedVectorsByteIdentical() throws {
        let iosData = try Data(contentsOf: Self.iosVectorURL())
        let androidData = try Data(contentsOf: Self.androidVectorURL())
        #expect(iosData == androidData, "iOS and Android bank-transfer-vectors-v1.json must be byte-for-byte identical")
        let decoded = try JSONDecoder().decode(VectorsFile.self, from: iosData)
        #expect(decoded.version == 1)
        let ids = Set(decoded.scenarios.map(\.id))
        for n in 1...22 {
            let id = String(format: "T%02d", n)
            #expect(ids.contains(id), "Missing required scenario \(id)")
        }
    }

    @Test("Esegue tutti gli scenari condivisi T01-T22 (+ T23-T25) su motore, store, memoria e SwiftData")
    func runAllTransferVectorScenarios() async throws {
        #if DEBUG
        let data = try Data(contentsOf: Self.iosVectorURL())
        let file = try JSONDecoder().decode(VectorsFile.self, from: data)
        let previousCurrency = UserDefaults.standard.string(forKey: "currencyCode")
        defer {
            if let previousCurrency { UserDefaults.standard.set(previousCurrency, forKey: "currencyCode") }
            else { UserDefaults.standard.removeObject(forKey: "currencyCode") }
        }

        for scenario in file.scenarios {
            try await executeScenario(scenario)
        }
        #endif
    }

    #if DEBUG
    private func executeScenario(_ scenario: VectorsFile.ScenarioDTO) async throws {
        let appCurrency = scenario.appCurrency ?? "EUR"
        UserDefaults.standard.set(appCurrency, forKey: "currencyCode")

        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext

        var accountsById: [String: Account] = [:]
        var allAccounts: [Account] = []
        for a in scenario.accounts {
            let accType: AccountType = {
                switch a.type {
                case "carta": return .carta
                case "risparmio": return .risparmio
                case "contanti": return .contanti
                default: return .conto
                }
            }()
            let acc = Account(name: a.name, type: accType, initialBalance: 1000)
            acc.id = try #require(UUID(uuidString: a.id))
            acc.isArchived = a.archived
            context.insert(acc)
            accountsById[a.id.lowercased()] = acc
            allAccounts.append(acc)
        }
        try context.save()

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("s83g-vec-\(scenario.id)-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = BankInboxStore(fileURL: dir.appendingPathComponent("inbox.json"), profilesProvider: { [] })
        let viewModel = BankInboxViewModel(store: store)
        await viewModel.setEnabled(true)

        for conn in scenario.connections {
            let accUUID = try #require(UUID(uuidString: conn.accountId))
            let ok = await viewModel.saveConnection(BankNotificationConnection(enabled: conn.enabled, bank: conn.source), for: accUUID)
            #expect(ok, "[\(scenario.id)] saveConnection failed for \(conn.source)")
        }

        let entitlement = EntitlementStore(
            cacheStore: InMemoryStoreCache(),
            sharedDefaults: UserDefaults(suiteName: "test.s83g.\(scenario.id).\(UUID().uuidString)")
        )
        entitlement.setDebugForceAccess("full")

        var draftIdByAlias: [String: String] = [:]
        var txByAlias: [String: Transaction] = [:]
        var splitTxIds: Set<UUID> = []
        var attachmentTxIds: Set<UUID> = []
        var modifiedRemotelyIds: Set<UUID> = []
        var undoTokenByDraftAlias: [String: BankTransferConversionUndoToken] = [:]
        var lastPairing: BankTransferPairingResult? = nil

        func buildSplitIndex() -> SplitIndex {
            let txs = (try? context.fetch(FetchDescriptor<Transaction>())) ?? []
            let fakeSplits: [SplitSnapshot] = splitTxIds.compactMap { txId in
                guard let tx = txs.first(where: { $0.id == txId }) else { return nil }
                return SplitSnapshot(
                    id: UUID(),
                    expenseTransactionId: tx.id,
                    mode: SplitLimits.modeEqual,
                    includeMe: true,
                    participantsJSON: "[]"
                )
            }
            return SplitIndex.build(
                splits: fakeSplits,
                payments: [],
                transactions: txs.map(SplitSnapshotAdapter.snapshot(of:)),
                currencyCode: appCurrency
            )
        }

        for (stepIdx, step) in scenario.steps.enumerated() {
            let tag = "[\(scenario.id)#\(stepIdx) \(step.op)]"
            let c = Comment(rawValue: tag)
            switch step.op {
            case "seedSelfName":
                let name = try #require(step.name, c)
                let ok = await viewModel.recordSelfName(name, at: step.at ?? 1733400000)
                #expect(ok, "\(tag) recordSelfName failed")

            case "seedPersonAlias":
                let cp = try #require(step.counterparty, c)
                let pid = try #require(step.personId, c)
                let ok = await viewModel.recordPersonAlias(counterpartyKey: cp, personId: pid, personLabel: step.personName, at: step.at ?? 1733400000)
                #expect(ok, "\(tag) recordPersonAlias failed")

            case "seedLearnedTransferPair":
                let dId = try #require(step.debitAccountId, c)
                let cId = try #require(step.creditAccountId, c)
                let ok = await viewModel.recordLearnedTransferPair(debitAccountId: dId, creditAccountId: cId, counterpartyKey: step.counterparty, at: step.at ?? 1733400000)
                #expect(ok, "\(tag) recordLearnedTransferPair failed")

            case "seedVerifiedLink":
                let src = try #require(step.sourceId, c)
                let kindRaw = try #require(step.kind, c)
                let kind = try #require(BankAccountIdentifierKind(rawValue: kindRaw), c)
                let suffix = try #require(step.suffix, c)
                let accUUID = try #require(step.accountId.flatMap(UUID.init(uuidString:)), c)
                let ok = await store.verifyIdentifierLink(sourceId: src, kind: kind, suffix: suffix, accountId: accUUID, nowEpochSeconds: step.at ?? 1733400000)
                #expect(ok, "\(tag) verifyIdentifierLink failed")
                await viewModel.reload()

            case "seedExistingTx":
                let alias = try #require(step.txAlias, c)
                let amountCents = try #require(step.amountCents, c)
                let amount = Decimal(amountCents) / Decimal(100)
                let date = Date(timeIntervalSince1970: TimeInterval(step.at ?? 1733500000))
                let accId = try #require(step.accountId, c)
                let acc = try #require(accountsById[accId.lowercased()], c)
                if step.isTransfer == true {
                    let creditId = try #require(step.creditAccountId, c)
                    let creditAcc = try #require(accountsById[creditId.lowercased()], c)
                    let groupId = step.transferGroupId ?? UUID().uuidString
                    let debitTx = Transaction(name: step.name ?? TransferPresentation.defaultStoredTitle, amount: amount, type: .uscita, category: "Giroconto", categoryIcon: "arrow.left.arrow.right", date: date, isDone: true, isTransfer: true, transferGroupId: groupId, account: acc)
                    let creditTx = Transaction(name: step.name ?? TransferPresentation.defaultStoredTitle, amount: amount, type: .entrata, category: "Giroconto", categoryIcon: "arrow.left.arrow.right", date: date, isDone: true, isTransfer: true, transferGroupId: groupId, account: creditAcc)
                    context.insert(debitTx)
                    context.insert(creditTx)
                    try context.save()
                    txByAlias[alias] = debitTx
                } else {
                    let dir: TransactionType = (step.direction == "in") ? .entrata : .uscita
                    let tx = Transaction(
                        name: step.name ?? "Spesa",
                        amount: amount,
                        type: dir,
                        category: "Altro",
                        date: date,
                        isDone: true,
                        recurringFrequency: step.isRecurring == true ? "mensile" : "",
                        templateId: step.isRecurring == true ? UUID().uuidString : "",
                        account: acc
                    )
                    context.insert(tx)
                    try context.save()
                    txByAlias[alias] = tx
                    if step.isSplit == true { splitTxIds.insert(tx.id) }
                    if step.hasAttachments == true { attachmentTxIds.insert(tx.id) }
                    if step.modifiedRemotely == true { modifiedRemotelyIds.insert(tx.id) }
                }

            case "ingest":
                let alias = try #require(step.draftAlias, c)
                let ch = BankNotificationChannel(rawValue: step.channel ?? "iosNotification") ?? .iosNotification
                let env = BankNotificationEnvelope(
                    channel: ch,
                    sourceId: step.sourceId ?? "generic",
                    sourceLabel: step.sourceLabel ?? "Banca",
                    title: step.title ?? "",
                    subtitle: "",
                    body: step.body ?? "",
                    postedAtEpochSeconds: step.at ?? 1733500000,
                    instrumentHint: step.instrumentHint
                )
                let item = await store.ingest(envelope: env, appCurrency: appCurrency, nowEpochSeconds: step.at ?? 1733500000, allowGenericSources: true)
                let draft = try #require(item, "\(tag) ingest returned nil")
                draftIdByAlias[alias] = draft.id
                await viewModel.reload()

            case "reconcilePairs":
                lastPairing = await viewModel.reconcileTransferPairs(accounts: allAccounts, nowEpochSeconds: step.now ?? 1733500200)

            case "assertPair":
                let debitId = try #require(step.debitAlias.flatMap { draftIdByAlias[$0] }, c)
                let creditId = try #require(step.creditAlias.flatMap { draftIdByAlias[$0] }, c)
                let expect = try #require(step.expect, c)
                let expPaired = try #require(expect.paired, c)
                let pid = BankTransferPairing.pairID(first: debitId, second: creditId)
                let pair = viewModel.snapshot.activeTransferPairs.first(where: { $0.id == pid })
                #expect((pair != nil) == expPaired, "\(tag) expected paired=\(expPaired), got \(String(describing: pair))")
                if let pair, expPaired {
                    if let tier = expect.tier { #expect(pair.tier.rawValue == tier, "\(tag) tier") }
                    if let state = expect.state { #expect(pair.state.rawValue == state, "\(tag) state") }
                    if let reason = expect.reason {
                        let actualReason = pair.reason.rawValue
                        #expect(actualReason == reason, "\(tag) reason got \(actualReason)")
                    }
                    if let fee = expect.feeCents { #expect(pair.feeCents == fee, "\(tag) feeCents") }
                    let rules = BankDraftAccounts(accounts: allAccounts, snapshot: viewModel.snapshot)
                    if let expDebit = expect.debitAccountId,
                       let dDraft = viewModel.snapshot.activeDrafts.first(where: { $0.id == debitId }) {
                        #expect(rules.resolveAssociation(dDraft).accountId?.uuidString.lowercased() == expDebit.lowercased(), "\(tag) debitAccountId")
                    }
                    if let expCredit = expect.creditAccountId,
                       let cDraft = viewModel.snapshot.activeDrafts.first(where: { $0.id == creditId }) {
                        #expect(rules.resolveAssociation(cDraft).accountId?.uuidString.lowercased() == expCredit.lowercased(), "\(tag) creditAccountId")
                    }
                    if let excluded = expect.excludedFromConfirmAll {
                        let isExcl = lastPairing?.excludedFromConfirmAllDraftIds.contains(debitId) == true &&
                            lastPairing?.excludedFromConfirmAllDraftIds.contains(creditId) == true
                        #expect(isExcl == excluded, "\(tag) excludedFromConfirmAll")
                    }
                }

            case "assertNoPairs":
                let activeCount = viewModel.snapshot.activeTransferPairs.count
                if let expCount = step.expectActivePairCount {
                    #expect(activeCount == expCount, "\(tag) activePairCount got \(activeCount)")
                }
                if let expAmb = step.expectAmbiguousCount {
                    #expect((lastPairing?.ambiguousChoices.count ?? 0) == expAmb, "\(tag) ambiguousCount")
                }

            case "assertAmbiguous":
                let anchorId = try #require(step.anchorAlias.flatMap { draftIdByAlias[$0] }, c)
                let expectedCandidates = Set((step.expectCandidateAliases ?? []).compactMap { draftIdByAlias[$0] })
                let found = lastPairing?.ambiguousChoices.first(where: { $0.anchorDraftId == anchorId })
                let choice = try #require(found, "\(tag) ambiguous choice not found for \(anchorId)")
                #expect(Set(choice.candidateDraftIds) == expectedCandidates, "\(tag) ambiguous candidates mismatch")

            case "promotePair":
                let debitId = try #require(step.debitAlias.flatMap { draftIdByAlias[$0] }, c)
                let creditId = try #require(step.creditAlias.flatMap { draftIdByAlias[$0] }, c)
                let pid = BankTransferPairing.pairID(first: debitId, second: creditId)
                await viewModel.promoteTransferPair(pairId: pid, nowEpochSeconds: step.now ?? 1733500210)
                lastPairing = await viewModel.reconcileTransferPairs(accounts: allAccounts, nowEpochSeconds: step.now ?? 1733500210)

            case "promoteDraftsAsPair":
                // T05b: scelta esplicita «Quale di questi?»; la riconciliazione la fa il passo successivo.
                let debitId = try #require(step.debitAlias.flatMap { draftIdByAlias[$0] }, c)
                let creditId = try #require(step.creditAlias.flatMap { draftIdByAlias[$0] }, c)
                await viewModel.promoteDraftsAsTransferPair(debitDraftId: debitId, creditDraftId: creditId, nowEpochSeconds: step.now ?? 1733507410)

            case "rejectPair":
                let debitId = try #require(step.debitAlias.flatMap { draftIdByAlias[$0] }, c)
                let creditId = try #require(step.creditAlias.flatMap { draftIdByAlias[$0] }, c)
                let pid = BankTransferPairing.pairID(first: debitId, second: creditId)
                await viewModel.rejectTransferPair(pairId: pid, nowEpochSeconds: step.now ?? 1733500210)

            case "confirmPair":
                let debitId = try #require(step.debitAlias.flatMap { draftIdByAlias[$0] }, c)
                let creditId = try #require(step.creditAlias.flatMap { draftIdByAlias[$0] }, c)
                let pid = BankTransferPairing.pairID(first: debitId, second: creditId)
                let pair = try #require((viewModel.snapshot.transferPairs ?? []).first(where: { $0.id == pid }), "\(tag) pair not found")
                let debitAcc = try #require(step.debitAccountId.flatMap { accountsById[$0.lowercased()] }, c)
                let creditAcc = try #require(step.creditAccountId.flatMap { accountsById[$0.lowercased()] }, c)
                let debitDraft = try #require(viewModel.snapshot.drafts.first(where: { $0.id == debitId }), c)
                let amountCents = step.transferAmountCents ?? debitDraft.amountCents ?? 0
                let amount = Decimal(amountCents) / Decimal(100)
                let ok = await BankDraftConfirmationService.confirmTransferPair(
                    pair,
                    debit: debitAcc,
                    credit: creditAcc,
                    transferAmount: amount,
                    date: Date(timeIntervalSince1970: TimeInterval(debitDraft.eventAtEpochSeconds)),
                    recordFeeAsExpense: step.recordFeeAsExpense ?? true,
                    currency: appCurrency,
                    nowEpochSeconds: step.now ?? 1733500250,
                    context: context,
                    viewModel: viewModel,
                    entitlementStore: entitlement
                )
                let expect = try #require(step.expect, c)
                #expect(ok == (expect.ok ?? true), "\(tag) confirmTransferPair ok")
                let txs = try context.fetch(FetchDescriptor<Transaction>())
                let transferLegs = txs.filter(\.isTransfer)
                let feeTxs = txs.filter { !$0.isTransfer }
                #expect(transferLegs.count == (expect.transferLegCount ?? 2), "\(tag) transferLegCount got \(transferLegs.count)")
                if expect.sameGroupId == true {
                    let groups = Set(transferLegs.map { $0.transferGroupId.lowercased() })
                    #expect(groups.count == 1, "\(tag) expected 1 transferGroupId, got \(groups)")
                }
                if let usesRef = expect.usesReferenceGroupId {
                    let refGroup = BankTransferDraft.groupID(for: debitDraft, debit: debitAcc.id, credit: creditAcc.id)?.uuidString.lowercased()
                    let actualGroup = transferLegs.first?.transferGroupId.lowercased()
                    #expect((actualGroup == refGroup) == usesRef, "\(tag) usesReferenceGroupId")
                }
                if let expFees = expect.feeExpenseCount {
                    #expect(feeTxs.count == expFees, "\(tag) feeExpenseCount got \(feeTxs.count)")
                }
                if let expFeeCents = expect.feeAmountCents {
                    let actualFeeCents = feeTxs.first.map { BankExistingTransactionMatcher.cents($0.amount) }
                    #expect(actualFeeCents == expFeeCents, "\(tag) feeAmountCents got \(String(describing: actualFeeCents))")
                }
                if let expStatus = expect.debitDraftStatus {
                    #expect(viewModel.snapshot.drafts.first(where: { $0.id == debitId })?.status.rawValue == expStatus, "\(tag) debitDraftStatus")
                }
                if let expStatus = expect.creditDraftStatus {
                    #expect(viewModel.snapshot.drafts.first(where: { $0.id == creditId })?.status.rawValue == expStatus, "\(tag) creditDraftStatus")
                }
                if let expPairState = expect.pairState {
                    #expect((viewModel.snapshot.transferPairs ?? []).first(where: { $0.id == pid })?.state.rawValue == expPairState, "\(tag) pairState")
                }

            case "assertSingleSideMatch":
                let draftId = try #require(step.draftAlias.flatMap { draftIdByAlias[$0] }, c)
                let draft = try #require(viewModel.snapshot.activeDrafts.first(where: { $0.id == draftId }), c)
                let rules = BankDraftAccounts(accounts: allAccounts, snapshot: viewModel.snapshot)
                let resolvedId = rules.resolveAssociation(draft).accountId
                let txs = try context.fetch(FetchDescriptor<Transaction>())
                let match = BankExistingTransactionMatcher.singleSideTransferMatch(
                    for: draft,
                    resolvedAccountId: resolvedId,
                    appCurrency: appCurrency,
                    in: txs,
                    splitIndex: buildSplitIndex(),
                    modifiedRemotelyIds: modifiedRemotelyIds,
                    attachmentTransactionIds: attachmentTxIds
                )
                let expect = try #require(step.expect, c)
                #expect((match != nil) == (expect.matched ?? false), "\(tag) matched")
                if let expTxAlias = expect.txAlias {
                    #expect(match?.transaction.id == txByAlias[expTxAlias]?.id, "\(tag) txAlias")
                }
                if let expCanConvert = expect.canConvert {
                    #expect(match?.canConvert == expCanConvert, "\(tag) canConvert")
                }

            case "convertToTransfer":
                let draftAlias = try #require(step.draftAlias, c)
                let draftId = try #require(draftIdByAlias[draftAlias], c)
                let draft = try #require(viewModel.snapshot.activeDrafts.first(where: { $0.id == draftId }), c)
                let txAlias = try #require(step.txAlias, c)
                let existingTx = try #require(txByAlias[txAlias], c)
                let origId = existingTx.id
                let debitAcc = try #require(step.debitAccountId.flatMap { accountsById[$0.lowercased()] }, c)
                let creditAcc = try #require(step.creditAccountId.flatMap { accountsById[$0.lowercased()] }, c)
                let token = await BankDraftConfirmationService.convertSingleSideToTransfer(
                    draft,
                    existingTransaction: existingTx,
                    debit: debitAcc,
                    credit: creditAcc,
                    splitIndex: buildSplitIndex(),
                    modifiedRemotelyIds: modifiedRemotelyIds,
                    attachmentTransactionIds: attachmentTxIds,
                    nowEpochSeconds: step.now ?? 1733500250,
                    context: context,
                    viewModel: viewModel,
                    entitlementStore: entitlement
                )
                let expect = try #require(step.expect, c)
                #expect((token != nil) == (expect.ok ?? true), "\(tag) convert ok")
                if let token { undoTokenByDraftAlias[draftAlias] = token }
                let txs = try context.fetch(FetchDescriptor<Transaction>())
                #expect((!txs.contains(where: { $0.id == origId })) == (expect.originalDeleted ?? true), "\(tag) originalDeleted")
                #expect(txs.filter(\.isTransfer).count == (expect.transferLegCount ?? 2), "\(tag) transferLegCount")
                #expect(viewModel.snapshot.drafts.first(where: { $0.id == draftId })?.status.rawValue == expect.draftStatus, "\(tag) draftStatus")

            case "undoConversion":
                let draftAlias = try #require(step.draftAlias, c)
                let draftId = try #require(draftIdByAlias[draftAlias], c)
                let token = try #require(undoTokenByDraftAlias[draftAlias], c)
                let ok = await BankDraftConfirmationService.undoTransferConversion(token, context: context, viewModel: viewModel)
                let expect = try #require(step.expect, c)
                #expect(ok == (expect.ok ?? true), "\(tag) undo ok")
                let txs = try context.fetch(FetchDescriptor<Transaction>())
                #expect(txs.contains(where: { $0.id == token.originalId }) == (expect.originalRestored ?? true), "\(tag) originalRestored")
                #expect(txs.filter(\.isTransfer).count == (expect.transferLegCount ?? 0), "\(tag) transferLegCount")
                #expect(viewModel.snapshot.drafts.first(where: { $0.id == draftId })?.status.rawValue == expect.draftStatus, "\(tag) draftStatus")

            case "assertManualTransferMatch":
                let draftId = try #require(step.draftAlias.flatMap { draftIdByAlias[$0] }, c)
                let draft = try #require(viewModel.snapshot.activeDrafts.first(where: { $0.id == draftId }), c)
                let rules = BankDraftAccounts(accounts: allAccounts, snapshot: viewModel.snapshot)
                let txs = try context.fetch(FetchDescriptor<Transaction>())
                let match = BankExistingTransactionMatcher.manualTransferMatch(
                    for: draft,
                    resolvedAccountId: rules.resolveAssociation(draft).accountId,
                    appCurrency: appCurrency,
                    in: txs,
                    accountRules: rules
                )
                let expect = try #require(step.expect, c)
                #expect((match != nil) == (expect.matched ?? false), "\(tag) matched")
                if let expDebit = expect.debitAccountId {
                    #expect(match?.debit?.account?.id.uuidString.lowercased() == expDebit.lowercased(), "\(tag) debitAccountId")
                }
                if let expCredit = expect.creditAccountId {
                    #expect(match?.credit?.account?.id.uuidString.lowercased() == expCredit.lowercased(), "\(tag) creditAccountId")
                }

            case "linkNoticeToManualTransfer":
                let draftId = try #require(step.draftAlias.flatMap { draftIdByAlias[$0] }, c)
                let draft = try #require(viewModel.snapshot.activeDrafts.first(where: { $0.id == draftId }), c)
                let rules = BankDraftAccounts(accounts: allAccounts, snapshot: viewModel.snapshot)
                let txs = try context.fetch(FetchDescriptor<Transaction>())
                let match = try #require(BankExistingTransactionMatcher.manualTransferMatch(
                    for: draft,
                    resolvedAccountId: rules.resolveAssociation(draft).accountId,
                    appCurrency: appCurrency,
                    in: txs,
                    accountRules: rules
                ), c)
                let ok = await BankDraftConfirmationService.linkNoticeToExistingTransfer(draft, transfer: match, context: context, viewModel: viewModel)
                let expect = try #require(step.expect, c)
                #expect(ok == (expect.ok ?? true), "\(tag) link ok")
                let txsAfter = try context.fetch(FetchDescriptor<Transaction>())
                #expect(txsAfter.count == (expect.totalTransactionCount ?? 2), "\(tag) totalTransactionCount")
                #expect(viewModel.snapshot.drafts.first(where: { $0.id == draftId })?.status.rawValue == expect.draftStatus, "\(tag) draftStatus")

            case "assertSingleTransferHint":
                let draftId = try #require(step.draftAlias.flatMap { draftIdByAlias[$0] }, c)
                let draft = try #require(viewModel.snapshot.activeDrafts.first(where: { $0.id == draftId }), c)
                let rules = BankDraftAccounts(accounts: allAccounts, snapshot: viewModel.snapshot)
                let hint = BankTransferPairing.singleDraftHint(
                    for: draft,
                    resolvedAccountId: rules.resolveAssociation(draft).accountId,
                    activeAccounts: allAccounts.filter { !$0.isArchived && $0.accountType != .contanti }
                        .map { (id: $0.id, name: $0.name, isCreditCard: $0.accountType == .carta) },
                    learnedTransferPairs: viewModel.snapshot.memoryTransferPairs ?? []
                )
                let expect = try #require(step.expect, c)
                switch expect.kind ?? "none" {
                case "learnedPair":
                    guard case .learnedPair(_, let creditId, _) = hint else {
                        Issue.record("\(tag) expected learnedPair, got \(String(describing: hint))")
                        return
                    }
                    #expect(creditId.uuidString.lowercased() == expect.targetAccountId?.lowercased(), "\(tag) targetAccountId")
                case "cardSettlement":
                    guard case .cardSettlement(let cardId) = hint else {
                        Issue.record("\(tag) expected cardSettlement, got \(String(describing: hint))")
                        return
                    }
                    #expect(cardId.uuidString.lowercased() == expect.targetAccountId?.lowercased(), "\(tag) targetAccountId")
                default:
                    #expect(hint == nil, "\(tag) expected nil hint")
                }

            case "assertExplicitOwnTransfer":
                let draftId = try #require(step.draftAlias.flatMap { draftIdByAlias[$0] }, c)
                let draft = try #require(viewModel.snapshot.activeDrafts.first(where: { $0.id == draftId }), c)
                #expect((draft.suggestsOwnTransfer == true) == (step.expectSuggestsOwnTransfer ?? true), "\(tag) suggestsOwnTransfer")
                #expect(viewModel.snapshot.activeTransferPairs.count == (step.expectPairCount ?? 0), "\(tag) pairCount")

            case "pruneAndReconcile":
                lastPairing = await viewModel.reconcileTransferPairs(
                    accounts: allAccounts,
                    nowEpochSeconds: step.now ?? 1738770400,
                    pruneExpired: true
                )
                if let expActive = step.expectActivePairCount {
                    #expect(viewModel.snapshot.activeTransferPairs.count == expActive, "\(tag) activePairCount")
                }
                if let survivingAlias = step.expectSurvivingDraftAlias, let survivingId = draftIdByAlias[survivingAlias] {
                    let surviving = try #require(viewModel.snapshot.activeDrafts.first(where: { $0.id == survivingId }), "\(tag) surviving draft missing")
                    if step.expectSurvivingPairIdNil == true {
                        #expect(surviving.pairId == nil, "\(tag) surviving draft pairId should be nil")
                    }
                }

            default:
                Issue.record("\(tag) unsupported op \(step.op)")
            }
        }
    }
    #endif

    @Test("T11 esteso: ricorrenza, allegati e modifica remota bloccano la conversione T10")
    func conversionBlockedForRecurringAttachmentsAndRemoteEdit() throws {
        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext
        let accA = Account(name: "UniCredit", type: .conto, initialBalance: 500)
        let accB = Account(name: "Revolut", type: .conto, initialBalance: 500)
        context.insert(accA)
        context.insert(accB)

        let baseEpoch: Int64 = 1_733_500_000
        let draft = BankDraftItem(
            id: UUID().uuidString,
            status: .pending,
            channel: .iosNotification,
            sourceId: "com.revolut.revolut",
            sourceLabel: "Revolut",
            direction: .in,
            kind: .transferIn,
            amountCents: 10_000,
            currency: "EUR",
            last4: nil,
            rawMerchant: nil,
            cleanedMerchant: nil,
            merchantKey: nil,
            displayName: "Bonifico",
            suggestedCategory: nil,
            suggestedAccountId: nil,
            eventAtEpochSeconds: baseEpoch + 120,
            createdAtEpochSeconds: baseEpoch + 120,
            resolvedAtEpochSeconds: nil,
            preauthSuspect: false,
            isFromSms: false,
            foreignCurrencyNotice: nil,
            fingerprint: nil,
            duplicateCount: 0,
            possibleDuplicateOfId: nil,
            linkedTransactionId: nil
        )

        // 1. Ricorrenza
        let recTx = Transaction(name: "Affitto", amount: 100, type: .uscita, date: Date(timeIntervalSince1970: TimeInterval(baseEpoch)), isDone: true, recurringFrequency: "mensile", templateId: UUID().uuidString, account: accA)
        let recMatch = BankExistingTransactionMatcher.singleSideTransferMatch(for: draft, resolvedAccountId: accB.id, appCurrency: "EUR", in: [recTx])
        #expect(recMatch?.canConvert == false)
        #expect(recMatch?.blockReason == .recurring)

        // 2. Allegati
        let attTx = Transaction(name: "Fattura", amount: 100, type: .uscita, date: Date(timeIntervalSince1970: TimeInterval(baseEpoch)), isDone: true, account: accA)
        let attMatch = BankExistingTransactionMatcher.singleSideTransferMatch(for: draft, resolvedAccountId: accB.id, appCurrency: "EUR", in: [attTx], attachmentTransactionIds: [attTx.id])
        #expect(attMatch?.canConvert == false)
        #expect(attMatch?.blockReason == .attachments)

        // 3. Modificato da altro dispositivo
        let remTx = Transaction(name: "Bonifico", amount: 100, type: .uscita, date: Date(timeIntervalSince1970: TimeInterval(baseEpoch)), isDone: true, account: accA)
        let remMatch = BankExistingTransactionMatcher.singleSideTransferMatch(for: draft, resolvedAccountId: accB.id, appCurrency: "EUR", in: [remTx], modifiedRemotelyIds: [remTx.id])
        #expect(remMatch?.canConvert == false)
        #expect(remMatch?.blockReason == .modifiedRemotely)
    }

    @Test("Chiavi localizzazione Strato 4 trasferimenti presenti e non vuote nelle 7 lingue iOS")
    func transferLocalizationKeysPresentAcrossSevenLanguages() throws {
        let langs = ["it", "en", "de", "es", "fr", "ja", "zh-Hans"]
        let keys = [
            "bank_notif_transfer_pair_title",
            "bank_notif_transfer_pair_badge",
            "bank_notif_transfer_separate",
            "bank_notif_transfer_suggested_banner",
            "bank_notif_transfer_yes_cta",
            "bank_notif_transfer_no_cta",
            "bank_notif_transfer_which_title",
            "bank_notif_transfer_convert_cta",
            "bank_notif_transfer_manual_match",
            "bank_notif_transfer_link_notice_cta",
            "bank_notif_transfer_last_time_hint",
            "bank_notif_transfer_record_fee_toggle"
        ]
        for lang in langs {
            let url = Self.repoRoot().appendingPathComponent("MoneyTracker/\(lang).lproj/Localizable.strings")
            let dict = try #require(NSDictionary(contentsOf: url) as? [String: String], "Cannot parse \(lang)")
            for key in keys {
                let value = dict[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                #expect(!value.isEmpty, "Missing key '\(key)' in \(lang).lproj")
            }
        }
    }
}
