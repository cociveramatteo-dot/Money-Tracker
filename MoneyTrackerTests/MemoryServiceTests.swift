import CryptoKit
import Foundation
import SQLite3
import SwiftData
import Testing
@testable import MoneyTracker

@Suite("MemoryService & MemoryStore S-83n1 (M05-M18, M21, M22)")
struct MemoryServiceTests {

    // MARK: - Shared Vectors Decoder

    private struct VectorsFile: Decodable {
        struct Constants: Decodable {
            let consolidatedMinConfirmations: Int
            let consolidatedWindowSeconds: Int64
            let staleObservedSeconds: Int64
            let maxNodes: Int
            let maxEdges: Int
            let maxEvidencesPerEdge: Int
            let maxFormats: Int
            let maxIgnoreSignatures: Int
            // Solo nei vettori supplementari (S-83n5): il file v1 congelato non lo contiene.
            let maxCompactedEventsPerEdge: Int?
        }
        struct ScopeParity: Decodable {
            let userId: String?
            let expectedScope: String
        }
        struct HistoryEntryDTO: Decodable {
            let counterpartyKey: String
            let direction: String
            let categoryId: String
            let accountId: String
            let amountCents: Int64
            let at: Int64
            let isTransfer: Bool?
            let isDone: Bool?
        }
        struct ExpectDTO: Decodable {
            let topAccountId: String?
            let topCategoryId: String?
            let topTitle: String?
            let topCreditAccountId: String?
            let topState: String?
            let conflict: Bool?
            let edges: Int?
            let edgeState: String?
            let evidenceRows: Int?
            let compactedEvents: Int?
            let confirmations: Int?
            let orderedAccountIds: [String]?
            let orderedCategoryIds: [String]?
            let orderedCreditAccountIds: [String]?
        }
        struct NamedCategory: Decodable {
            let name: String
            let id: UUID
        }
        struct StepDTO: Decodable {
            let op: String
            let target: String?
            let eventId: String?
            let at: Int64?
            let now: Int64?
            let sourceKey: String?
            let identifierKind: String?
            let identifierSuffix: String?
            let accountId: String?
            let chosenAccountId: String?
            let counterpartyKey: String?
            let direction: String?
            let categoryId: String?
            let categoryLabel: String?
            let title: String?
            let debitAccountId: String?
            let creditAccountId: String?
            let userId: String?
            let enabled: Bool?
            let activeAccountIds: [String]?
            let validCategoryIds: [String]?
            let entries: [HistoryEntryDTO]?
            let categories: [NamedCategory]?
            let count: Int?
            let expect: ExpectDTO?
        }
        struct ScenarioDTO: Decodable {
            let id: String
            let description: String
            let initialUserId: String?
            let demoMode: Bool?
            let steps: [StepDTO]
        }

        let version: Int
        let constants: Constants
        let scopeParity: [ScopeParity]
        let scenarios: [ScenarioDTO]
    }

    private static func repoRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static func makeTempDir(_ prefix: String = "s83n1-mem") -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func sha256File(_ url: URL) throws -> String {
        let data = try Data(contentsOf: url)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Schema & Shared Vectors Parity (M05, M07, M08, M09, M10, M11, M16, M17, M18)

    @Test("Frozen memory-schema-v1.sql loads cleanly and matches user_version = 1")
    func schemaV1Integrity() throws {
        let schemaURL = Self.repoRoot().appendingPathComponent("MoneyTracker/Memory/memory-schema-v1.sql")
        let diskSQL = try String(contentsOf: schemaURL, encoding: .utf8)
        let statements = MemoryStore.splitSQLStatements(diskSQL)
        #expect(statements.count >= 12)
        #expect(diskSQL.contains("PRAGMA user_version = 1;"))

        let dir = Self.makeTempDir("schema")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = MemoryStore(directoryURL: dir, scope: "local", accessMode: .readWrite)
        #expect(store.isWritable)
        #expect(store.status == .ready)
        let excluded = (try? store.fileURL.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup) ?? false
        #expect(excluded)
        store.close()
    }

    @Test("Shared memory-vectors-v1.json scope parity and all scenarios pass (M05, M07-M11, M16-M18)")
    func sharedVectorsParityM16() async throws {
        let url = Self.repoRoot().appendingPathComponent("MoneyTrackerTests/Fixtures/memory-vectors-v1.json")
        try await runVectors(Data(contentsOf: url))
    }

    @Test("S-83n4 supplemental memory vectors match Android byte for byte and run on iOS")
    func supplementalMemoryVectors() async throws {
        let name = "memory-vectors-v1-parita.json"
        let root = Self.repoRoot()
        let bytes = try Data(contentsOf: root.appendingPathComponent("MoneyTrackerTests/Fixtures/\(name)"))
        let android = root.appendingPathComponent("03_CODICE/bucktrail-android/app/src/test/resources/\(name)")
        #expect(bytes == (try Data(contentsOf: android)))
        try await runVectors(bytes)
    }

    private func runVectors(_ bytes: Data) async throws {
        let file = try JSONDecoder().decode(VectorsFile.self, from: bytes)
        #expect(file.version == 1)

        // 1. Scope SHA-256 parity
        for item in file.scopeParity {
            #expect(MemoryScope.scope(for: item.userId) == item.expectedScope)
        }

        let limits = MemoryLimits(
            consolidatedMinConfirmations: file.constants.consolidatedMinConfirmations,
            consolidatedWindowSeconds: file.constants.consolidatedWindowSeconds,
            staleObservedSeconds: file.constants.staleObservedSeconds,
            maxNodes: file.constants.maxNodes,
            maxEdges: file.constants.maxEdges,
            maxEvidencesPerEdge: file.constants.maxEvidencesPerEdge,
            maxFormats: file.constants.maxFormats,
            maxIgnoreSignatures: file.constants.maxIgnoreSignatures
        )
        if let cap = file.constants.maxCompactedEventsPerEdge {
            #expect(cap == MemoryLimits().maxCompactedEventsPerEdge)
        }

        // 2. Execute all shared scenarios
        for scenario in file.scenarios {
            let dir = Self.makeTempDir("vec-\(scenario.id)")
            defer { try? FileManager.default.removeItem(at: dir) }

            let service = MemoryService(
                directoryURL: dir,
                userId: scenario.initialUserId,
                demoMode: scenario.demoMode ?? false,
                accessMode: .readWrite,
                limits: limits
            )

            for (idx, step) in scenario.steps.enumerated() {
                let ctx = "\(scenario.id) step \(idx) (\(step.op))"
                switch step.op {
                case "correct":
                    let eventId = try #require(step.eventId, "\(ctx)")
                    let at = try #require(step.at, "\(ctx)")
                    switch step.target {
                    case "account":
                        let kind = try #require(step.identifierKind.flatMap(MemoryIdentifierKind.init(rawValue:)), "\(ctx)")
                        _ = await service.correctAccount(
                            sourceKey: try #require(step.sourceKey),
                            kind: kind,
                            suffix: step.identifierSuffix ?? "",
                            accountId: try #require(step.accountId),
                            eventId: eventId,
                            at: at
                        )
                    case "category":
                        let dirVal = try #require(step.direction.flatMap(BankMovementDirection.init(rawValue:)), "\(ctx)")
                        _ = await service.correctCategory(
                            counterpartyKey: try #require(step.counterpartyKey),
                            direction: dirVal,
                            categoryId: try #require(step.categoryId),
                            categoryLabel: step.categoryLabel,
                            eventId: eventId,
                            at: at
                        )
                    case "title":
                        _ = await service.correctTitle(
                            counterpartyKey: try #require(step.counterpartyKey),
                            title: try #require(step.title),
                            eventId: eventId,
                            at: at
                        )
                    case "transferPair":
                        _ = await service.correctTransferPair(
                            debitAccountId: try #require(step.debitAccountId),
                            creditAccountId: try #require(step.creditAccountId),
                            counterpartyKey: step.counterpartyKey,
                            eventId: eventId,
                            at: at
                        )
                    default:
                        Issue.record("Unknown correct target \(String(describing: step.target)) in \(ctx)")
                    }

                case "confirm":
                    let eventId = try #require(step.eventId, "\(ctx)")
                    let at = try #require(step.at, "\(ctx)")
                    switch step.target {
                    case "account":
                        let kind = try #require(step.identifierKind.flatMap(MemoryIdentifierKind.init(rawValue:)), "\(ctx)")
                        _ = await service.confirmAccount(
                            sourceKey: try #require(step.sourceKey),
                            kind: kind,
                            suffix: step.identifierSuffix ?? "",
                            accountId: try #require(step.accountId),
                            eventId: eventId,
                            at: at
                        )
                    case "category":
                        let dirVal = try #require(step.direction.flatMap(BankMovementDirection.init(rawValue:)), "\(ctx)")
                        _ = await service.confirmCategory(
                            counterpartyKey: try #require(step.counterpartyKey),
                            direction: dirVal,
                            categoryId: try #require(step.categoryId),
                            categoryLabel: step.categoryLabel,
                            eventId: eventId,
                            at: at
                        )
                    case "title":
                        _ = await service.confirmTitle(
                            counterpartyKey: try #require(step.counterpartyKey),
                            title: try #require(step.title),
                            eventId: eventId,
                            at: at
                        )
                    case "transferPair":
                        _ = await service.confirmTransferPair(
                            debitAccountId: try #require(step.debitAccountId),
                            creditAccountId: try #require(step.creditAccountId),
                            counterpartyKey: step.counterpartyKey,
                            eventId: eventId,
                            at: at
                        )
                    default:
                        Issue.record("Unknown confirm target \(String(describing: step.target)) in \(ctx)")
                    }

                case "recordAssumed":
                    let kind = try #require(step.identifierKind.flatMap(MemoryIdentifierKind.init(rawValue:)), "\(ctx)")
                    _ = await service.recordAssumedAccount(
                        sourceKey: try #require(step.sourceKey),
                        kind: kind,
                        suffix: step.identifierSuffix ?? "",
                        accountId: try #require(step.accountId),
                        eventId: try #require(step.eventId),
                        at: try #require(step.at)
                    )

                case "contradict":
                    let kind = try #require(step.identifierKind.flatMap(MemoryIdentifierKind.init(rawValue:)), "\(ctx)")
                    _ = await service.contradictAccount(
                        sourceKey: try #require(step.sourceKey),
                        kind: kind,
                        suffix: step.identifierSuffix ?? "",
                        chosenAccountId: try #require(step.chosenAccountId),
                        eventId: try #require(step.eventId),
                        at: try #require(step.at)
                    )

                case "revoke":
                    let eventId = try #require(step.eventId, "\(ctx)")
                    let at = try #require(step.at, "\(ctx)")
                    switch step.target {
                    case "account":
                        let kind = try #require(step.identifierKind.flatMap(MemoryIdentifierKind.init(rawValue:)), "\(ctx)")
                        _ = await service.revokeAccount(
                            sourceKey: try #require(step.sourceKey),
                            kind: kind,
                            suffix: step.identifierSuffix ?? "",
                            accountId: try #require(step.accountId),
                            eventId: eventId,
                            at: at
                        )
                    case "category":
                        let dirVal = try #require(step.direction.flatMap(BankMovementDirection.init(rawValue:)), "\(ctx)")
                        _ = await service.revokeCategory(
                            counterpartyKey: try #require(step.counterpartyKey),
                            direction: dirVal,
                            categoryId: try #require(step.categoryId),
                            eventId: eventId,
                            at: at
                        )
                    case "title":
                        _ = await service.revokeTitle(
                            counterpartyKey: try #require(step.counterpartyKey),
                            title: try #require(step.title),
                            eventId: eventId,
                            at: at
                        )
                    case "transferPair":
                        _ = await service.revokeTransferPair(
                            debitAccountId: try #require(step.debitAccountId),
                            creditAccountId: try #require(step.creditAccountId),
                            counterpartyKey: step.counterpartyKey,
                            eventId: eventId,
                            at: at
                        )
                    default:
                        Issue.record("Unknown revoke target in \(ctx)")
                    }

                case "undo":
                    _ = await service.undo(eventId: try #require(step.eventId))

                case "switchAccount":
                    await service.switchAccount(userId: step.userId)

                case "setDemoMode":
                    await service.setDemoMode(try #require(step.enabled as Bool?))

                case "forgetAll":
                    await service.forgetAll()

                case "rebuildHistory":
                    let mapped: [MemoryHistoryEntry] = (step.entries ?? []).compactMap { dto in
                        guard let dir = BankMovementDirection(rawValue: dto.direction) else { return nil }
                        return MemoryHistoryEntry(
                            counterpartyKey: dto.counterpartyKey,
                            direction: dir,
                            categoryId: dto.categoryId,
                            accountId: dto.accountId,
                            amountCents: dto.amountCents,
                            at: dto.at,
                            isTransfer: dto.isTransfer ?? false,
                            isDone: dto.isDone ?? true
                        )
                    }
                    _ = await service.rebuildHistoryIndex(entries: mapped, force: true)

                case "confirmSeries":
                    let count = try #require(step.count)
                    let eventPrefix = try #require(step.eventId)
                    let counterparty = try #require(step.counterpartyKey)
                    let category = try #require(step.categoryId)
                    let at = try #require(step.at)
                    for index in 0..<count {
                        #expect(await service.confirmCategory(
                            counterpartyKey: counterparty, direction: .out, categoryId: category,
                            eventId: "\(eventPrefix)-\(index)", at: at + Int64(index)
                        ), "\(ctx)")
                    }

                case "prune":
                    #expect(await service.runMaintenancePrune(), "\(ctx)")

                case "checkStorage":
                    let expected = try #require(step.expect)
                    if let edges = expected.edges {
                        #expect(await service.counts().edges == edges, "\(ctx)")
                    }
                    if let state = expected.edgeState {
                        let store = MemoryStore(directoryURL: dir, scope: await service.currentScope(), accessMode: .readOnly)
                        defer { store.close() }
                        let rows = try store.query(
                            """
                            SELECT e.state, e.confirmations, e.payload,
                                   (SELECT COUNT(*) FROM evidence WHERE edge_id = e.id)
                            FROM edge e JOIN node a ON a.id = e.from_id JOIN node b ON b.id = e.to_id
                            WHERE a.key = ? AND b.key = ? AND e.rel = 'categorized';
                            """,
                            bind: {
                                MemoryStore.bindText($0, 1, step.counterpartyKey)
                                MemoryStore.bindText($0, 2, step.categoryId)
                            },
                            map: { stmt in
                                (MemoryStore.columnText(stmt, 0), Int(sqlite3_column_int(stmt, 1)),
                                 MemoryEdgePayload.decode(MemoryStore.columnText(stmt, 2)),
                                 Int(sqlite3_column_int(stmt, 3)))
                            }
                        )
                        let row = try #require(rows.first, "\(ctx)")
                        #expect(rows.count == 1, "\(ctx)")
                        #expect(row.0 == state, "\(ctx)")
                        #expect(row.1 == expected.confirmations, "\(ctx)")
                        #expect(row.2.compactedEvents?.count ?? 0 == expected.compactedEvents, "\(ctx)")
                        #expect(row.3 == expected.evidenceRows, "\(ctx)")
                        let legacyRows = try store.query(
                            "SELECT COUNT(*) FROM meta WHERE key GLOB 'compacted:*' OR key GLOB 'baseline:*';"
                        ) { sqlite3_column_int($0, 0) }
                        #expect(legacyRows == [0], "\(ctx)")
                    }

                case "rebuildNamedHistory":
                    let categories = (step.categories ?? []).map { item in
                        let category = Category(name: item.name, icon: "cart")
                        category.id = item.id
                        return category
                    }
                    let tx = Transaction(
                        name: try #require(step.counterpartyKey), amount: 10, type: .uscita,
                        category: try #require(step.categoryLabel), date: Date(timeIntervalSince1970: 100)
                    )
                    let snapshot = MemoryHistoryExtractor.makeEntries(transactions: [tx], categories: categories)
                    #expect(snapshot.entries.count == 1, "\(ctx)")
                    #expect(await service.rebuildHistoryIndex(entries: snapshot.entries, force: true), "\(ctx)")

                case "suggestAccount":
                    let kind = try #require(step.identifierKind.flatMap(MemoryIdentifierKind.init(rawValue:)), "\(ctx)")
                    let res = await service.suggestAccount(
                        sourceKey: try #require(step.sourceKey),
                        kind: kind,
                        suffix: step.identifierSuffix ?? "",
                        activeAccountIds: Set(step.activeAccountIds ?? []),
                        now: try #require(step.now)
                    )
                    let exp = try #require(step.expect, "\(ctx)")
                    #expect(res.topAccountId == exp.topAccountId, "\(ctx)")
                    #expect(res.topState?.rawValue == exp.topState, "\(ctx)")
                    if let conflict = exp.conflict {
                        #expect(res.conflict == conflict, "\(ctx)")
                    }
                    if let ordered = exp.orderedAccountIds {
                        #expect(res.orderedAccountIds == ordered, "\(ctx)")
                    }

                case "suggestCategory":
                    let dirVal = try #require(step.direction.flatMap(BankMovementDirection.init(rawValue:)), "\(ctx)")
                    let res = await service.suggestCategory(
                        counterpartyKey: try #require(step.counterpartyKey),
                        direction: dirVal,
                        validCategoryIds: Set(step.validCategoryIds ?? []),
                        now: try #require(step.now)
                    )
                    let exp = try #require(step.expect, "\(ctx)")
                    #expect(res.topCategoryId == exp.topCategoryId, "\(ctx)")
                    #expect(res.topState?.rawValue == exp.topState, "\(ctx)")
                    if let ordered = exp.orderedCategoryIds {
                        #expect(res.orderedCategoryIds == ordered, "\(ctx)")
                    }

                case "suggestTitle":
                    let res = await service.suggestTitle(
                        counterpartyKey: try #require(step.counterpartyKey),
                        now: try #require(step.now)
                    )
                    let exp = try #require(step.expect, "\(ctx)")
                    #expect(res.topTitle == exp.topTitle, "\(ctx)")
                    #expect(res.topState?.rawValue == exp.topState, "\(ctx)")

                case "pairTransfer":
                    let res = await service.pairTransfer(
                        debitAccountId: try #require(step.debitAccountId),
                        counterpartyKey: step.counterpartyKey,
                        activeAccountIds: Set(step.activeAccountIds ?? []),
                        now: try #require(step.now)
                    )
                    let exp = try #require(step.expect, "\(ctx)")
                    #expect(res.topCreditAccountId == exp.topCreditAccountId, "\(ctx)")
                    #expect(res.topState?.rawValue == exp.topState, "\(ctx)")
                    if let ordered = exp.orderedCreditAccountIds {
                        #expect(res.orderedCreditAccountIds == ordered, "\(ctx)")
                    }

                default:
                    Issue.record("Unknown op \(step.op) in \(ctx)")
                }
            }
            await service.close()
        }
    }

    // MARK: - M06: Later Transaction Deletion Keeps Learned Knowledge

    @MainActor
    @Test("M06: deleting a transaction a week later does not unlearn verified knowledge")
    func laterDeletionKeepsLinkM06() async throws {
        let dir = Self.makeTempDir("m06")
        defer { try? FileManager.default.removeItem(at: dir) }

        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext
        let cat = Category(name: "Spesa", icon: "cart.fill")
        let acc = Account(name: "UniCredit", type: .conto, initialBalance: 0)
        let tx = Transaction(name: "Esselunga", amount: Decimal(string: "42.50")!, type: .uscita, category: "Spesa", date: Date(), account: acc)
        context.insert(cat)
        context.insert(acc)
        context.insert(tx)
        try context.save()

        let service = MemoryService(directoryURL: dir, userId: nil, accessMode: .readWrite)
        _ = await service.correctCategory(
            counterpartyKey: "esselunga",
            direction: .out,
            categoryId: cat.id.uuidString,
            categoryLabel: "Spesa",
            eventId: "\(tx.id.uuidString)|1",
            at: 1_796_000_000
        )

        // Delete the transaction a week later and rebuild S12
        context.delete(tx)
        try context.save()
        let remaining = try context.fetch(FetchDescriptor<Transaction>())
        let snapshot = MemoryHistoryExtractor.makeEntries(transactions: remaining, categories: [cat])
        _ = await service.rebuildHistoryIndex(entries: snapshot.entries, fingerprint: snapshot.fingerprint, force: true)

        // Verified knowledge must remain intact
        let suggestion = await service.suggestCategory(
            counterpartyKey: "esselunga",
            direction: .out,
            validCategoryIds: [cat.id.uuidString],
            now: 1_796_604_800
        )
        #expect(suggestion.topCategoryId == cat.id.uuidString)
        #expect(suggestion.topState == .verified)
        await service.close()
    }

    // MARK: - M10: Forget All Preserves Inbox & Transactions, Rebuilds S12

    @MainActor
    @Test("M10: forgetMemory clears SQLite memory without touching inbox drafts or transactions and rebuilds S12")
    func forgetAllIntegrationM10() async throws {
        let dir = Self.makeTempDir("m10")
        defer { try? FileManager.default.removeItem(at: dir) }

        let inboxURL = dir.appendingPathComponent("bank-inbox-v1.json")
        let memory = MemoryService(directoryURL: dir, userId: nil, accessMode: .readWrite)
        let store = BankInboxStore(fileURL: inboxURL, profilesProvider: { [] }, memoryService: memory)

        let accId = UUID()
        let link = BankAccountLink(
            id: UUID(), sourceId: "unicredit", kind: .card, suffix: "2813",
            accountId: accId, label: "Carta principale", verified: true, enabled: true, updatedAtEpochSeconds: 1_796_000_000
        )
        #expect(await store.saveAccountLink(link))
        let draft = await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "unicredit", sourceLabel: "UniCredit",
                title: "", subtitle: "", body: "Pagamento carta ***2813 18,90 EUR presso ESSELUNGA",
                postedAtEpochSeconds: 1_796_000_100
            ),
            nowEpochSeconds: 1_796_000_100, allowGenericSources: true
        )
        #expect(draft != nil)

        // Forget all memory
        await store.forgetMemory()
        let snapAfterForget = await store.reloadFromDisk()
        #expect(snapAfterForget.accountLinks?.isEmpty == true)
        #expect(snapAfterForget.activeDrafts.count == 1)

        // Rebuild S12 from SwiftData transactions
        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext
        let cat = Category(name: "Spesa", icon: "cart.fill")
        let acc = Account(name: "UniCredit", type: .conto, initialBalance: 0)
        let tx = Transaction(name: "Esselunga", amount: Decimal(string: "18.90")!, type: .uscita, category: "Spesa", date: Date(timeIntervalSince1970: 1_796_000_100), account: acc)
        context.insert(cat)
        context.insert(acc)
        context.insert(tx)
        try context.save()

        let extracted = MemoryHistoryExtractor.makeEntries(transactions: [tx], categories: [cat])
        #expect(await memory.rebuildHistoryIndex(entries: extracted.entries, fingerprint: extracted.fingerprint))
        let catSuggestion = await memory.suggestCategory(
            counterpartyKey: "esselunga", direction: .out, validCategoryIds: [cat.id.uuidString], now: 1_796_000_200
        )
        #expect(catSuggestion.topCategoryId == cat.id.uuidString)
        #expect(catSuggestion.topState == .history)
        await memory.close()
    }

    // MARK: - M11: Crash Recovery Between Confirmation and Memory Update (§29.4.2)

    @Test("M11: confirmed draft with learnedAt == nil is recovered once idempotently on restart")
    func crashRecoveryPendingLearningM11() async throws {
        let dir = Self.makeTempDir("m11")
        defer { try? FileManager.default.removeItem(at: dir) }

        let inboxURL = dir.appendingPathComponent("bank-inbox-v1.json")
        let accId = UUID()
        let draftId = UUID().uuidString

        // Simulate state persisted on disk right before a crash prior to memory learning
        let evidence = BankAccountEvidence.parse(
            "pagamento carta ***2813 12,40 eur presso bar nnao mm",
            kind: .cardPayment, direction: .out, ownTransfer: false
        )
        let unlearnedDraft = BankDraftItem(
            id: draftId,
            status: .confirmed,
            channel: .iosNotification,
            sourceId: "unicredit",
            sourceLabel: "UniCredit",
            direction: .out,
            kind: .cardPayment,
            amountCents: 1240,
            currency: "EUR",
            last4: "2813",
            rawMerchant: "BAR NNAO MM",
            cleanedMerchant: "Bar Nnao Mm",
            merchantKey: "bar nnao mm",
            displayName: "Bar Nnao Mm",
            suggestedCategory: nil,
            suggestedAccountId: nil,
            eventAtEpochSeconds: 1_796_000_000,
            createdAtEpochSeconds: 1_796_000_000,
            resolvedAtEpochSeconds: 1_796_000_050,
            preauthSuspect: false,
            isFromSms: false,
            foreignCurrencyNotice: nil,
            fingerprint: nil,
            accountEvidence: evidence,
            duplicateCount: 0,
            possibleDuplicateOfId: nil,
            linkedTransactionId: UUID().uuidString,
            existingMatchDismissed: nil,
            learnedAt: nil,
            pendingLearning: BankDraftLearningPayload(
                accountId: accId.uuidString,
                accountObservations: [BankAccountObservationRecord(BankAccountObservation(accountId: accId, role: .local))],
                counterpartyKey: "bar nnao mm",
                customName: "Bar Sotto Casa",
                categoryId: "Cibo",
                categoryLabel: "Cibo",
                changedName: true,
                changedCategory: true
            )
        )
        var crashSnapshot = BankInboxSnapshot()
        crashSnapshot.drafts = [unlearnedDraft]
        try JSONEncoder().encode(crashSnapshot).write(to: inboxURL)

        let memory = MemoryService(directoryURL: dir, userId: nil, accessMode: .readWrite)
        let reopened = BankInboxStore(fileURL: inboxURL, profilesProvider: { [] }, memoryService: memory)

        // First restart recovers the single pending draft
        let recoveredFirst = await reopened.recoverPendingLearning(nowEpochSeconds: 1_796_000_100)
        #expect(recoveredFirst == 1)

        // Second restart does nothing (learnedAt is stamped)
        let recoveredSecond = await reopened.recoverPendingLearning(nowEpochSeconds: 1_796_000_200)
        #expect(recoveredSecond == 0)

        let snap = await reopened.reloadFromDisk()
        let savedDraft = try #require(snap.drafts.first(where: { $0.id == draftId }))
        #expect(savedDraft.learnedAt == 1_796_000_100)
        #expect(savedDraft.pendingLearning == nil)
        #expect(snap.accountLinks?.contains(where: { $0.suffix == "2813" && $0.accountId == accId && !$0.verified }) == true)

        let titleSug = await memory.suggestTitle(counterpartyKey: "bar nnao mm", now: 1_796_000_300)
        #expect(titleSug.topTitle == "Bar Sotto Casa")
        #expect(titleSug.topState == .verified)

        let catSug = await memory.suggestCategory(
            counterpartyKey: "bar nnao mm", direction: .out, validCategoryIds: ["Cibo"], now: 1_796_000_300
        )
        #expect(catSug.topCategoryId == "Cibo")
        #expect(catSug.topState == .verified)
        await memory.close()
    }

    // MARK: - M12: Non-Destructive One-Time Legacy Import on a Copy (§29.8)

    @Test("M12: one-time legacy import migrates links, merchantMemory, userRules without modifying legacy files or duplicating on restart")
    func legacyOneTimeImportOnCopyM12() async throws {
        let dir = Self.makeTempDir("m12-copy")
        defer { try? FileManager.default.removeItem(at: dir) }

        let inboxURL = dir.appendingPathComponent("bank-inbox-v1.json")
        let linksURL = dir.appendingPathComponent("bank-account-links-v1.json")

        let accUni = UUID()
        let accFineco = UUID()
        let legacyLinks = [
            BankAccountLink(
                id: UUID(), sourceId: "unicredit", kind: .card, suffix: "6344",
                accountId: accUni, label: "Debito", verified: true, enabled: true, updatedAtEpochSeconds: 1_795_000_000
            ),
            BankAccountLink(
                id: UUID(), sourceId: "fineco", kind: .card, suffix: "2813",
                accountId: accFineco, label: nil, verified: false, enabled: true, updatedAtEpochSeconds: 1_795_000_100
            )
        ]
        var legacyInbox = BankInboxSnapshot()
        legacyInbox.enabled = true
        legacyInbox.merchantMemory = [
            MerchantMemoryRule(
                merchantKey: "esselunga milano",
                rawExample: "ESSELUNGA MILANO",
                customName: "Esselunga",
                categoryName: "Spesa",
                updatedAtEpochSeconds: 1_795_100_000
            )
        ]
        legacyInbox.userRules = [
            UserBankRule(
                id: "rule-1",
                sourceId: "unicredit",
                containsKeyword: "enel energia",
                direction: .out,
                kind: .directDebit,
                categoryName: "Casa"
            )
        ]
        legacyInbox.accountConnections = [
            accUni.uuidString: BankNotificationConnection(enabled: true, bank: "UniCredit")
        ]

        try JSONEncoder().encode(legacyLinks).write(to: linksURL)
        try JSONEncoder().encode(legacyInbox).write(to: inboxURL)

        let linksHashBefore = try Self.sha256File(linksURL)
        let inboxHashBefore = try Self.sha256File(inboxURL)

        // First launch: triggers one-time import
        let mem1 = MemoryService(directoryURL: dir, userId: nil, accessMode: .readWrite)
        let store1 = BankInboxStore(fileURL: inboxURL, profilesProvider: { [] }, memoryService: mem1)
        let snap1 = await store1.currentSnapshot()
        #expect(snap1.accountLinks?.count == 2)
        #expect(snap1.accountLinks?.contains(legacyLinks[0]) == true)
        #expect(snap1.accountLinks?.contains(legacyLinks[1]) == true)
        #expect(await mem1.hasCompletedLegacyImport())

        let counts1 = await mem1.counts()
        let titleSug = await mem1.suggestTitle(counterpartyKey: "esselunga milano", now: 1_796_000_000)
        #expect(titleSug.topTitle == "Esselunga")
        #expect(titleSug.topState == .verified)
        let catSug = await mem1.suggestCategory(
            counterpartyKey: "esselunga milano", direction: .out, validCategoryIds: ["Spesa"], now: 1_796_000_000
        )
        #expect(catSug.topCategoryId == "Spesa")
        #expect(catSug.topState == .verified)
        await mem1.close()

        // Second launch: must NOT duplicate edges or evidences
        let mem2 = MemoryService(directoryURL: dir, userId: nil, accessMode: .readWrite)
        let store2 = BankInboxStore(fileURL: inboxURL, profilesProvider: { [] }, memoryService: mem2)
        let snap2 = await store2.currentSnapshot()
        #expect(snap2.accountLinks?.count == 2)
        let counts2 = await mem2.counts()
        #expect(counts2 == counts1)
        await mem2.close()

        // Legacy files MUST remain byte-for-byte intact
        #expect(try Self.sha256File(linksURL) == linksHashBefore)
        #expect(try Self.sha256File(inboxURL) == inboxHashBefore)
    }

    // MARK: - Riunione S-83 (B1/B2): logout svuota i collegamenti legacy e conserva la memoria dell'account

    @Test("Logout: il file legacy dei collegamenti si svuota, l'account successivo non li eredita, la memoria di chi esce resta")
    func logoutClearsLegacyLinksAndKeepsMemory() async throws {
        let dir = Self.makeTempDir("logout-legacy")
        defer { try? FileManager.default.removeItem(at: dir) }
        let inboxURL = dir.appendingPathComponent("bank-inbox-v1.json")
        let linksURL = dir.appendingPathComponent("bank-account-links-v1.json")
        let suite = "logout-legacy-\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let link = BankAccountLink(
            id: UUID(), sourceId: "unicredit", kind: .card, suffix: "6344",
            accountId: UUID(), label: nil, verified: true, enabled: true, updatedAtEpochSeconds: 1_795_000_000
        )
        try JSONEncoder().encode([link]).write(to: linksURL)

        let memA = MemoryService(directoryURL: dir, userId: "utente-a", accessMode: .readWrite)
        let storeA = BankInboxStore(fileURL: inboxURL, profilesProvider: { [] }, memoryService: memA)
        #expect(await storeA.currentSnapshot().accountLinks == [link])
        await storeA.clearAll(legacyDefaultsSuite: suite, deleteMemory: false)
        #expect(await memA.loadAccountLinks() == [link])
        await memA.close()
        #expect(try JSONDecoder().decode([BankAccountLink].self, from: Data(contentsOf: linksURL)).isEmpty)

        let memB = MemoryService(directoryURL: dir, userId: "utente-b", accessMode: .readWrite)
        let storeB = BankInboxStore(fileURL: inboxURL, profilesProvider: { [] }, memoryService: memB)
        #expect(await storeB.currentSnapshot().accountLinks?.isEmpty != false)
        await memB.close()
    }

    // MARK: - S-83n3: aggiornamento dei collegamenti per differenza (B3c) e quarantene (B3)

    @Test("replaceAccountLinks conserva arco ed evidenze dei collegamenti invariati e non perde quelli con etichetta rifiutata")
    func replaceAccountLinksIsDiffBased() async throws {
        let dir = Self.makeTempDir("replace-diff")
        defer { try? FileManager.default.removeItem(at: dir) }
        let memory = MemoryService(directoryURL: dir, userId: nil, accessMode: .readWrite)
        let link = BankAccountLink(
            id: UUID(), sourceId: "unicredit", kind: .card, suffix: "6344",
            accountId: UUID(), label: "Debito", verified: true, enabled: true, updatedAtEpochSeconds: 1_795_000_000
        )
        let other = BankAccountLink(
            id: UUID(), sourceId: "fineco", kind: .card, suffix: "2813",
            accountId: UUID(), label: nil, verified: false, enabled: true, updatedAtEpochSeconds: 1_795_000_100
        )
        #expect(await memory.replaceAccountLinks([link, other], now: 1_795_000_200))
        let before = await memory.counts()

        // Stesso elenco: niente archi o evidenze ricreati.
        #expect(await memory.replaceAccountLinks([link, other], now: 1_795_000_300))
        #expect(await memory.counts() == before)

        // Etichetta con un IBAN completo: non si salva, l'etichetta già nota resta e il cambio di stato passa.
        var sensitive = link
        sensitive.label = "IT60X0542811101000000123456"
        sensitive.enabled = false
        #expect(await memory.replaceAccountLinks([sensitive, other], now: 1_795_000_400))
        #expect(await memory.loadAccountLinks().contains { $0.id == link.id && $0.label == "Debito" && !$0.enabled })

        // Un collegamento tolto dall'elenco sparisce davvero.
        #expect(await memory.replaceAccountLinks([link], now: 1_795_000_500))
        #expect(await memory.loadAccountLinks().map(\.id) == [link.id])
        await memory.close()
    }

    @Test("Lo stesso utente con id maiuscolo (iOS) o minuscolo (Android) apre la stessa memoria")
    func userIdCaseDoesNotChangeScope() async throws {
        let dir = Self.makeTempDir("scope-case")
        defer { try? FileManager.default.removeItem(at: dir) }
        let link = BankAccountLink(
            id: UUID(), sourceId: "unicredit", kind: .card, suffix: "6344",
            accountId: UUID(), label: nil, verified: true, enabled: true, updatedAtEpochSeconds: 1_795_000_000
        )
        let upper = MemoryService(directoryURL: dir, userId: "A1B2C3D4-E5F6-4789-ABCD-0123456789AB", accessMode: .readWrite)
        #expect(await upper.replaceAccountLinks([link], now: 1_795_000_100))
        await upper.close()
        let lower = MemoryService(directoryURL: dir, userId: "a1b2c3d4-e5f6-4789-abcd-0123456789ab", accessMode: .readWrite)
        #expect(await lower.loadAccountLinks().map(\.id) == [link.id])
        await lower.close()
    }

    @Test("Dimentica tutto cancella anche le copie in quarantena (.corrupt, .N.corrupt)")
    func forgetAllRemovesQuarantinedCopies() async throws {
        let dir = Self.makeTempDir("forget-quarantine")
        defer { try? FileManager.default.removeItem(at: dir) }
        let fileName = MemoryScope.fileName(for: MemoryScope.localScope)
        for name in ["\(fileName).corrupt", "\(fileName).1.corrupt", "\(fileName).1.corrupt-wal"] {
            try Data("x".utf8).write(to: dir.appendingPathComponent(name))
        }
        let memory = MemoryService(directoryURL: dir, userId: nil, accessMode: .readWrite)
        await memory.forgetAll()
        await memory.close()
        let left = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.contains(".corrupt") }
        #expect(left.isEmpty)
    }

    // MARK: - M13: Corrupt Memory File Recovery

    @Test("M13: corrupt SQLite file is moved to .corrupt, emits one-time notice, and recovers from intact legacy files")
    func corruptFileRecoveryM13() async throws {
        let dir = Self.makeTempDir("m13")
        defer { try? FileManager.default.removeItem(at: dir) }

        let inboxURL = dir.appendingPathComponent("bank-inbox-v1.json")
        let linksURL = dir.appendingPathComponent("bank-account-links-v1.json")
        let dbURL = dir.appendingPathComponent("memory-v1-local.sqlite")

        let accId = UUID()
        let legacyLink = BankAccountLink(
            id: UUID(), sourceId: "fineco", kind: .card, suffix: "2813",
            accountId: accId, label: "Fineco", verified: true, enabled: true, updatedAtEpochSeconds: 1_795_000_000
        )
        try JSONEncoder().encode([legacyLink]).write(to: linksURL)
        try JSONEncoder().encode(BankInboxSnapshot()).write(to: inboxURL)
        try Data("NOT A VALID SQLITE FILE CORRUPT BYTES 1234567890".utf8).write(to: dbURL)

        let memory = MemoryService(directoryURL: dir, userId: nil, accessMode: .readWrite)
        #expect(await memory.storeStatus() == .corruptRecovered)
        #expect(await memory.consumeCorruptionNotice() == true)
        #expect(await memory.consumeCorruptionNotice() == false)
        #expect(FileManager.default.fileExists(atPath: dbURL.appendingPathExtension("corrupt").path))

        let store = BankInboxStore(fileURL: inboxURL, profilesProvider: { [] }, memoryService: memory)
        let snap = await store.currentSnapshot()
        #expect(snap.accountLinks == [legacyLink])
        await memory.close()
    }

    @Test("A second corrupt file preserves the first quarantine and uses .1.corrupt")
    func secondCorruptionPreservesFirstArchive() async throws {
        let dir = Self.makeTempDir("second-corruption")
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent(MemoryScope.fileName(for: "local"))
        let first = Data(repeating: 0x41, count: 512)
        let second = Data(repeating: 0x42, count: 512)

        try first.write(to: dbURL)
        let firstOpen = MemoryService(directoryURL: dir)
        #expect(await firstOpen.storeStatus() == .corruptRecovered)
        await firstOpen.close()

        try second.write(to: dbURL)
        let secondOpen = MemoryService(directoryURL: dir)
        #expect(await secondOpen.storeStatus() == .corruptRecovered)
        #expect(try Data(contentsOf: dbURL.appendingPathExtension("corrupt")) == first)
        #expect(try Data(contentsOf: dbURL.appendingPathExtension("1.corrupt")) == second)
        await secondOpen.close()
    }

    @Test("SQLite access failure on a WAL sidecar leaves the healthy database in place")
    func accessErrorDoesNotQuarantine() async throws {
        let dir = Self.makeTempDir("cannot-open")
        let fm = FileManager.default
        defer { try? fm.removeItem(at: dir) }
        let writer = MemoryService(directoryURL: dir)
        #expect(await writer.correctTitle(counterpartyKey: "market", title: "Market", eventId: "keep", at: 100))
        let dbURL = await writer.databaseURL()
        await writer.close()
        let healthyBytes = try Data(contentsOf: dbURL)

        let walURL = URL(fileURLWithPath: dbURL.path + "-wal")
        let savedWAL = dir.appendingPathComponent("saved-wal")
        if fm.fileExists(atPath: walURL.path) {
            try fm.moveItem(at: walURL, to: savedWAL)
        }
        try fm.createDirectory(at: walURL, withIntermediateDirectories: false)
        let memory = MemoryService(directoryURL: dir)
        #expect(await memory.storeStatus() == .readOnlyUnavailable)
        #expect(await memory.consumeCorruptionNotice() == false)
        #expect(try Data(contentsOf: dbURL) == healthyBytes)
        #expect(try fm.contentsOfDirectory(atPath: dir.path).allSatisfy { !$0.contains(".corrupt") })
        await memory.close()

        try fm.removeItem(at: walURL)
        if fm.fileExists(atPath: savedWAL.path) {
            try fm.moveItem(at: savedWAL, to: walURL)
        }
        let reopened = MemoryService(directoryURL: dir)
        #expect(await reopened.suggestTitle(counterpartyKey: "market", now: 101).topTitle == "Market")
        await reopened.close()
    }

    @Test("Read-only write failures are counted while sensitive input is rejected before writing")
    func failedWriteCountDistinguishesReadOnlyFromSensitiveRejection() async {
        let dir = Self.makeTempDir("failed-writes")
        defer { try? FileManager.default.removeItem(at: dir) }
        let writer = MemoryService(directoryURL: dir)
        let reader = MemoryService.readOnly(directoryURL: dir)
        #expect(await reader.storeStatus() == .ready)
        #expect(await reader.failedWriteCount() == 0)
        #expect(await reader.correctTitle(counterpartyKey: "market", title: "Market", eventId: "valid", at: 100) == false)
        #expect(await reader.failedWriteCount() == 1)
        #expect(await reader.confirmCategory(counterpartyKey: "market", direction: .out, categoryId: "food",
                                             eventId: "valid-category", at: 101) == false)
        #expect(await reader.failedWriteCount() == 2)
        #expect(await reader.correctTitle(counterpartyKey: "market", title: "OTP 482913", eventId: "sensitive", at: 102) == false)
        #expect(await reader.failedWriteCount() == 2)
        #expect(await writer.counts().edges == 0)
        await reader.close()
        await writer.close()
    }

    @Test("S12 fingerprint is independent of order and changes when one field changes")
    func historyFingerprintIsOrderIndependentAndChangesWithAmount() {
        let market = MemoryHistoryEntry(counterpartyKey: "market", direction: .out, categoryId: "food",
                                        accountId: "bank", amountCents: 500, at: 100)
        let salary = MemoryHistoryEntry(counterpartyKey: "salary", direction: .in, categoryId: "",
                                        accountId: "bank", amountCents: 200_000, at: 200)
        let edited = MemoryHistoryEntry(counterpartyKey: "market", direction: .out, categoryId: "food",
                                        accountId: "bank", amountCents: 501, at: 100)
        let before = MemoryHistoryExtractor.fingerprint(of: [market, salary])
        #expect(MemoryHistoryExtractor.fingerprint(of: [salary, market]) == before)
        #expect(MemoryHistoryExtractor.fingerprint(of: [edited, salary]) != before)
    }

    // MARK: - M14: Higher user_version Disables Memory Safely

    @Test("M14: future SQLite user_version disables memory cleanly without crash or writes")
    func futureSchemaVersionDisablesMemoryM14() async throws {
        let dir = Self.makeTempDir("m14")
        defer { try? FileManager.default.removeItem(at: dir) }

        let dbURL = dir.appendingPathComponent("memory-v1-local.sqlite")
        var rawDb: OpaquePointer?
        #expect(sqlite3_open_v2(dbURL.path, &rawDb, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK)
        #expect(sqlite3_exec(rawDb, "CREATE TABLE future_t(id INTEGER PRIMARY KEY); PRAGMA user_version = 99;", nil, nil, nil) == SQLITE_OK)
        sqlite3_close_v2(rawDb)

        let memory = MemoryService(directoryURL: dir, userId: nil, accessMode: .readWrite)
        #expect(await memory.storeStatus() == .disabledFutureVersion(99))
        #expect(await memory.correctTitle(counterpartyKey: "esselunga", title: "Esselunga", eventId: "e1", at: 100) == false)
        let sug = await memory.suggestTitle(counterpartyKey: "esselunga", now: 200)
        #expect(sug == .empty)
        await memory.close()

        // Verify database user_version was never overwritten
        var verifyDb: OpaquePointer?
        #expect(sqlite3_open_v2(dbURL.path, &verifyDb, SQLITE_OPEN_READONLY, nil) == SQLITE_OK)
        var stmt: OpaquePointer?
        #expect(sqlite3_prepare_v2(verifyDb, "PRAGMA user_version;", -1, &stmt, nil) == SQLITE_OK)
        #expect(sqlite3_step(stmt) == SQLITE_ROW)
        #expect(sqlite3_column_int(stmt, 0) == 99)
        sqlite3_finalize(stmt)
        sqlite3_close_v2(verifyDb)
    }

    // MARK: - M15: 50,000 Edges Pruning & Evidence Compaction (> 20)

    @Test("M15: pruning at 50,000 edges removes oldest observed first and never deletes verified or revoked; >20 evidences compact")
    func pruningAt50000EdgesAndCompactionM15() async throws {
        let dir = Self.makeTempDir("m15")
        defer { try? FileManager.default.removeItem(at: dir) }

        let memory = MemoryService(directoryURL: dir, userId: nil, accessMode: .readWrite)

        // 1. Seed 5 verified edges and 2 revoked edges
        for i in 0..<5 {
            #expect(await memory.correctCategory(
                counterpartyKey: "verified-cp-\(i)", direction: .out,
                categoryId: "cat-v-\(i)", eventId: "ev-v-\(i)", at: 1_790_000_000 + Int64(i)
            ))
        }
        for i in 0..<2 {
            #expect(await memory.correctCategory(
                counterpartyKey: "revoked-cp-\(i)", direction: .out,
                categoryId: "cat-r-\(i)", eventId: "ev-r-\(i)", at: 1_790_000_100 + Int64(i)
            ))
            #expect(await memory.revokeCategory(
                counterpartyKey: "revoked-cp-\(i)", direction: .out,
                categoryId: "cat-r-\(i)", eventId: "ev-rev-\(i)", at: 1_790_000_200 + Int64(i)
            ))
        }

        // 2. Test >20 evidence compaction + dirty repair on one edge
        for i in 1...25 {
            #expect(await memory.confirmCategory(
                counterpartyKey: "compact-cp", direction: .out,
                categoryId: "cat-compact", eventId: "compact-ev-\(i)", at: 1_791_000_000 + Int64(i)
            ))
        }
        let dbURL = await memory.databaseURL()
        await memory.close()

        // 3. Bulk-insert 50,050 observed edges directly in a single SQLite transaction (fast!)
        var rawDb: OpaquePointer?
        #expect(sqlite3_open_v2(dbURL.path, &rawDb, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
        #expect(sqlite3_exec(rawDb, "BEGIN IMMEDIATE;", nil, nil, nil) == SQLITE_OK)
        #expect(sqlite3_exec(rawDb, "INSERT INTO node(kind, key, scope, label, created_at) VALUES('counterparty', 'bulk-from', '', NULL, 1790000000);", nil, nil, nil) == SQLITE_OK)
        let fromId = sqlite3_last_insert_rowid(rawDb)
        #expect(sqlite3_exec(rawDb, "INSERT INTO node(kind, key, scope, label, created_at) VALUES('category', 'bulk-to', '', NULL, 1790000000);", nil, nil, nil) == SQLITE_OK)
        let toId = sqlite3_last_insert_rowid(rawDb)

        var insertStmt: OpaquePointer?
        let sql = "INSERT INTO edge(from_id, to_id, rel, context, state, confirmations, corrections, contradictions, first_at, last_at, origin, revision) VALUES(?, ?, 'categorized', ?, 'observed', 1, 0, 0, ?, ?, 'bulk', 1);"
        #expect(sqlite3_prepare_v2(rawDb, sql, -1, &insertStmt, nil) == SQLITE_OK)
        for i in 0..<50_050 {
            let ts: Int64 = 1_700_000_000 + Int64(i)
            let ctx = "bulk=\(i)"
            sqlite3_bind_int64(insertStmt, 1, fromId)
            sqlite3_bind_int64(insertStmt, 2, toId)
            sqlite3_bind_text(insertStmt, 3, ctx, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            sqlite3_bind_int64(insertStmt, 4, ts)
            sqlite3_bind_int64(insertStmt, 5, ts)
            #expect(sqlite3_step(insertStmt) == SQLITE_DONE)
            sqlite3_reset(insertStmt)
        }
        sqlite3_finalize(insertStmt)
        // Also corrupt edge.confirmations and set meta.dirty = 1 to verify startup repair (§29.3)
        #expect(sqlite3_exec(rawDb, "UPDATE edge SET confirmations = 999 WHERE id IN (SELECT e.id FROM edge e JOIN node n ON n.id = e.from_id WHERE n.key = 'compact-cp');", nil, nil, nil) == SQLITE_OK)
        #expect(sqlite3_exec(rawDb, "INSERT INTO meta(key, value) VALUES('dirty', '1') ON CONFLICT(key) DO UPDATE SET value = '1';", nil, nil, nil) == SQLITE_OK)
        #expect(sqlite3_exec(rawDb, "COMMIT;", nil, nil, nil) == SQLITE_OK)
        sqlite3_close_v2(rawDb)

        // 4. Reopen (runs dirty repair!) and run maintenance prune
        let reopened = MemoryService(directoryURL: dir, userId: nil, accessMode: .readWrite)
        #expect(await reopened.runMaintenancePrune())
        let counts = await reopened.counts()
        #expect(counts.edges <= 50_000)

        // Verify ALL 5 verified edges survived pruning
        for i in 0..<5 {
            let sug = await reopened.suggestCategory(
                counterpartyKey: "verified-cp-\(i)", direction: .out,
                validCategoryIds: ["cat-v-\(i)"], now: 1_796_000_000
            )
            #expect(sug.topCategoryId == "cat-v-\(i)")
            #expect(sug.topState == .verified)
        }

        // Verify ALL 2 revoked tombstones survived pruning (confirm cannot resurrect them)
        for i in 0..<2 {
            _ = await reopened.confirmCategory(
                counterpartyKey: "revoked-cp-\(i)", direction: .out,
                categoryId: "cat-r-\(i)", eventId: "post-prune-\(i)", at: 1_796_000_500
            )
            let sug = await reopened.suggestCategory(
                counterpartyKey: "revoked-cp-\(i)", direction: .out,
                validCategoryIds: ["cat-r-\(i)"], now: 1_796_000_600
            )
            #expect(sug.topCategoryId == nil)
        }

        // Verify evidence compaction kept <= 20 active rows and dirty repair restored exact confirmations = 25
        var checkDb: OpaquePointer?
        #expect(sqlite3_open_v2(dbURL.path, &checkDb, SQLITE_OPEN_READONLY, nil) == SQLITE_OK)
        var qStmt: OpaquePointer?
        let checkSQL = """
            SELECT e.confirmations, (SELECT COUNT(*) FROM evidence ev WHERE ev.edge_id = e.id AND ev.void = 0)
            FROM edge e JOIN node n ON n.id = e.from_id WHERE n.key = 'compact-cp';
        """
        #expect(sqlite3_prepare_v2(checkDb, checkSQL, -1, &qStmt, nil) == SQLITE_OK)
        #expect(sqlite3_step(qStmt) == SQLITE_ROW)
        #expect(sqlite3_column_int(qStmt, 0) == 25)
        #expect(sqlite3_column_int(qStmt, 1) == 20)
        sqlite3_finalize(qStmt)
        sqlite3_close_v2(checkDb)
        await reopened.close()
        let fileSize = try #require(dbURL.resourceValues(forKeys: [.fileSizeKey]).fileSize)
        #expect(fileSize < 10_000_000)
    }

    @Test("Older iOS evidence keeps counters and caps void rows when reopened")
    func oldIOSCompactionNormalizesVoidEvidence() async throws {
        let dir = Self.makeTempDir("old-ios-compaction")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = MemoryStore(directoryURL: dir, scope: "local", accessMode: .readWrite)
        try store.inTransaction {
            try store.execute("""
                INSERT INTO node(id,kind,key,created_at) VALUES (1,'counterparty','market',0),(2,'category','food',0);
                INSERT INTO edge(id,from_id,to_id,rel,context,state,first_at,last_at,origin,payload)
                VALUES (1,1,2,'categorized','dir=out','observed',1,23,'test','{"compactedConfirmations":4}');
                WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<23)
                INSERT INTO evidence(edge_id,event_id,kind,at,void)
                SELECT 1,'legacy-'||i,'confirm',i,i<=3 FROM n;
                DELETE FROM meta WHERE key='evidence_payload_v1';
                INSERT INTO meta(key,value) VALUES ('dirty','1');
                """)
        }
        store.close()

        let memory = MemoryService(directoryURL: dir)
        #expect(await memory.counts().evidences == 20)
        #expect(await memory.confirmCategory(counterpartyKey: "market", direction: .out, categoryId: "food",
                                             eventId: "legacy-1", at: 1) == false)
        let reader = MemoryStore(directoryURL: dir, scope: "local", accessMode: .readOnly)
        let counts = try reader.query("SELECT confirmations FROM edge;") { sqlite3_column_int($0, 0) }
        #expect(counts == [24])
        #expect(try reader.edgePayload(edgeId: 1).compactedEvents == ["legacy-1", "legacy-2", "legacy-3"])
        reader.close()
        await memory.close()
    }

    @Test("S-83n5: compacted event IDs are capped per edge, oldest dropped, counters kept")
    func compactedEventIdsAreCapped() async throws {
        let dir = Self.makeTempDir("compacted-cap")
        defer { try? FileManager.default.removeItem(at: dir) }
        var limits = MemoryLimits()
        limits.maxCompactedEventsPerEdge = 5
        let memory = MemoryService(directoryURL: dir, limits: limits)
        for i in 1...30 {
            #expect(await memory.confirmCategory(counterpartyKey: "market", direction: .out, categoryId: "food",
                                                 eventId: "ev-\(i)", at: Int64(i)))
        }
        #expect(await memory.confirmCategory(counterpartyKey: "market", direction: .out, categoryId: "food",
                                             eventId: "ev-10", at: 10) == false)
        await memory.close()

        let reader = MemoryStore(directoryURL: dir, scope: "local", accessMode: .readOnly)
        defer { reader.close() }
        let counts = try reader.query("SELECT confirmations FROM edge;") { sqlite3_column_int($0, 0) }
        #expect(counts == [30])
        #expect(try reader.edgePayload(edgeId: 1).compactedEvents == ["ev-6", "ev-7", "ev-8", "ev-9", "ev-10"])
    }

    // MARK: - M21: Read-Only Intent Under Write Lock Proceeds Within 200 ms

    @Test("M21: read-only intent proceeds without memory within ~200 ms when DB is exclusively locked and never creates or writes DB")
    func readOnlyIntentLockedAndNoWritesM21() async throws {
        // Part A: when DB does not exist, read-only intent never creates it
        let emptyDir = Self.makeTempDir("m21-empty")
        defer { try? FileManager.default.removeItem(at: emptyDir) }
        let roInbox = BankInboxStore(
            fileURL: emptyDir.appendingPathComponent("bank-inbox-v1.json"),
            profilesProvider: { [] },
            memoryReadOnly: true
        )
        let firstDraft = await roInbox.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "unicredit", sourceLabel: "UniCredit",
                title: "", subtitle: "", body: "Pagamento di 9,50 EUR presso BAR CENTRALE",
                postedAtEpochSeconds: 1_796_000_000
            ),
            nowEpochSeconds: 1_796_000_000, allowGenericSources: true
        )
        #expect(firstDraft != nil)
        #expect(!FileManager.default.fileExists(atPath: emptyDir.appendingPathComponent("memory-v1-local.sqlite").path))

        // Part B: when DB exists and is held under an EXCLUSIVE write lock, read-only intent completes fast without blocking
        let lockedDir = Self.makeTempDir("m21-locked")
        defer { try? FileManager.default.removeItem(at: lockedDir) }
        let inboxURL = lockedDir.appendingPathComponent("bank-inbox-v1.json")

        let writerMem = MemoryService(directoryURL: lockedDir, userId: nil, accessMode: .readWrite)
        let accId = UUID()
        _ = await writerMem.correctAccount(
            sourceKey: "unicredit", kind: .card, suffix: "2813",
            accountId: accId.uuidString, eventId: "w1", at: 1_796_000_000
        )
        let dbURL = await writerMem.databaseURL()
        await writerMem.close()

        // Acquire an EXCLUSIVE lock in rollback/exclusive locking mode so readers get SQLITE_BUSY
        var locker: OpaquePointer?
        #expect(sqlite3_open_v2(dbURL.path, &locker, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
        #expect(sqlite3_exec(locker, "PRAGMA locking_mode = EXCLUSIVE; BEGIN EXCLUSIVE;", nil, nil, nil) == SQLITE_OK)
        defer {
            sqlite3_exec(locker, "ROLLBACK;", nil, nil, nil)
            sqlite3_close_v2(locker)
        }

        let intentStore = BankInboxStore(
            fileURL: inboxURL,
            profilesProvider: { [] },
            memoryReadOnly: true
        )
        let start = Date()
        let ingested = await intentStore.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "unicredit", sourceLabel: "UniCredit",
                title: "", subtitle: "", body: "Pagamento carta ***2813 14,00 EUR presso BAR CENTRALE",
                postedAtEpochSeconds: 1_796_000_100
            ),
            nowEpochSeconds: 1_796_000_100, allowGenericSources: true
        )
        let elapsed = Date().timeIntervalSince(start)
        #expect(ingested != nil)
        // Must proceed promptly after the 200 ms busy_timeout (generous upper bound for CI load)
        #expect(elapsed < 1.5)
    }

    // MARK: - M22: What-If ("E se") Scenarios Do Not Affect Memory Suggestions

    @MainActor
    @Test("M22: hypothetical What-If scenario items never pollute MemoryService suggestions or history_index")
    func whatIfScenarioIsolationM22() async throws {
        let dir = Self.makeTempDir("m22")
        defer { try? FileManager.default.removeItem(at: dir) }

        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext
        let cat = Category(name: "Viaggi", icon: "airplane")
        context.insert(cat)
        try context.save()

        // Evaluate a hypothetical "E se" scenario with a fictional merchant/item
        let baseline = WhatIfBaseline(id: "all", name: nil, today: Decimal(1000), endOfMonth: Decimal(1000))
        let items = [
            WhatIfHypothesis(amountText: "500", isIncome: false, name: "Hotel Fantasma", isOn: true)
        ]
        let projected = WhatIfScenario.result(baseline: baseline, items: items)
        #expect(projected.todayWith == Decimal(500))
        #expect(projected.delta == Decimal(-500))

        // Extract real SwiftData transactions for S12: must contain zero What-If items
        let realTxs = try context.fetch(FetchDescriptor<Transaction>())
        let extracted = MemoryHistoryExtractor.makeEntries(transactions: realTxs, categories: [cat])
        let memory = MemoryService(directoryURL: dir, userId: nil, accessMode: .readWrite)
        _ = await memory.rebuildHistoryIndex(entries: extracted.entries, fingerprint: extracted.fingerprint, force: true)

        let titleSug = await memory.suggestTitle(counterpartyKey: "hotel fantasma", now: 1_796_000_000)
        let catSug = await memory.suggestCategory(
            counterpartyKey: "hotel fantasma", direction: .out, validCategoryIds: [cat.id.uuidString], now: 1_796_000_000
        )
        #expect(titleSug == .empty)
        #expect(catSug == .empty)
        #expect(await memory.counts().historyRows == 0)
        await memory.close()
    }

    // MARK: - Sensitive Data Guard (§12, §29.2)

    @Test("Sensitive values (full IBAN, full card number, OTP) are rejected by MemoryService")
    func rejectsSensitiveData() async {
        let dir = Self.makeTempDir("privacy")
        defer { try? FileManager.default.removeItem(at: dir) }

        let memory = MemoryService(directoryURL: dir, userId: nil, accessMode: .readWrite)
        #expect(await memory.correctTitle(counterpartyKey: "IT60X0542811101000000123456", title: "Bonifico", eventId: "s1", at: 100) == false)
        #expect(await memory.correctTitle(counterpartyKey: "bar", title: "OTP 482913", eventId: "s2", at: 100) == false)
        #expect(await memory.correctAccount(sourceKey: "unicredit", kind: .card, suffix: "4532015112830366", accountId: UUID().uuidString, eventId: "s3", at: 100) == false)
        #expect(await memory.counts().edges == 0)
        await memory.close()
    }
}
