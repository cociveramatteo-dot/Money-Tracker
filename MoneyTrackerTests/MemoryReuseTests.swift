import Foundation
import Testing
@testable import MoneyTracker

@Suite("S-83n3 · Memory reuse")
struct MemoryReuseTests {
    struct Vectors: Decodable {
        struct Case: Decodable {
            let id: String
            let party: String
            let guided: String?
            let category: String?
            let title: String?
            let accountId: String?
            let cents: Int64?
            let expected: String?
        }
        let version: Int
        let categoryId: String
        let participantId: UUID
        let splitId: UUID
        let epoch: Int64
        let cases: [Case]
    }

    private var testDirectory: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent() }

    private func vectors() throws -> Vectors {
        let local = testDirectory.appendingPathComponent("Fixtures/memory-reuse-vectors-v1.json")
        let counterpart = testDirectory.deletingLastPathComponent().appendingPathComponent(
            "03_CODICE/bucktrail-android/app/src/test/resources/memory-reuse-vectors-v1.json"
        )
        let data = try Data(contentsOf: local)
        #expect(data == (try Data(contentsOf: counterpart)))
        let vectors = try JSONDecoder().decode(Vectors.self, from: data)
        #expect(vectors.version == 1)
        #expect(vectors.cases.map(\.id) == ["M01", "M02", "M03", "M04", "M19", "M20"])
        return vectors
    }

    @Test func bankManualAndGuidedCategoriesM01ThroughM04() async throws {
        let vectors = try vectors()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let writer = MemoryService(directoryURL: directory)
        let first = try #require(vectors.cases.first)
        let initialCatalog = [MemoryReuse.CategoryChoice(id: vectors.categoryId, name: "Spesa")]
        let empty = await MemoryReuse.category(for: first.party, direction: .out, catalog: initialCatalog, service: writer)
        #expect(empty == nil)
        #expect(await writer.correctCategory(
            counterpartyKey: first.party, direction: .out, categoryId: vectors.categoryId,
            categoryLabel: first.category, eventId: "bank-confirmation", at: vectors.epoch, origin: "inbox"
        ))
        let reader = MemoryService.readOnly(directoryURL: directory)
        for vector in vectors.cases.prefix(4) {
            let catalog = vector.category.map { [MemoryReuse.CategoryChoice(id: vectors.categoryId, name: $0)] } ?? []
            let bankOrManual = await MemoryReuse.category(
                for: vector.party, direction: .out, catalog: catalog, service: reader, now: vectors.epoch
            )
            #expect(bankOrManual?.name == vector.expected, "\(vector.id)")
            if let guided = vector.guided {
                let proposal = await MemoryReuse.category(
                    for: guided, direction: .out, catalog: catalog, service: reader, now: vectors.epoch
                )
                let choices = IntentCategoryMenu.movementChoices(
                    all: ["Altro", "Spesa"], nameSuggestion: proposal.map { .init(category: $0.name, source: .keyword) }
                )
                #expect(choices.first?.id == vector.expected)
            }
        }
        #expect(await MemoryReuse.category(for: first.party, direction: .in, catalog: initialCatalog, service: reader) == nil)
    }

    @Test func recurringM19() async throws {
        let vectors = try vectors()
        let vector = try #require(vectors.cases.first { $0.id == "M19" })
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let writer = MemoryService(directoryURL: directory)
        let title = try #require(vector.title)
        let cents = try #require(vector.cents)
        let id = try #require(vector.expected)
        #expect(await writer.correctTitle(counterpartyKey: vector.party, title: title, eventId: vector.id, at: vectors.epoch))
        let reader = MemoryService.readOnly(directoryURL: directory)
        let remembered = try #require(await reader.suggestTitle(counterpartyKey: vector.party, now: vectors.epoch).topTitle)
        let expected = ExistingTxForDedup(id: id, name: title, direction: .out, amountCents: cents,
                                         accountId: vector.accountId, dateEpochSeconds: vectors.epoch, isDone: false, isTransfer: false)
        #expect(MemoryReuse.recurringMatches(title: remembered, cents: cents, eventAt: vectors.epoch,
                                            accountId: vector.accountId, candidates: [expected]) == id)
        #expect(MemoryReuse.recurringMatches(title: remembered, cents: cents, eventAt: vectors.epoch,
                                            accountId: "other-account", candidates: [expected]) == nil)
        #expect(MemoryReuse.recurringMatches(title: remembered, cents: cents, eventAt: vectors.epoch,
                                            accountId: vector.accountId, candidates: [expected, expected]) == nil)
    }

    @Test func refundM20() async throws {
        let vectors = try vectors()
        let vector = try #require(vectors.cases.first { $0.id == "M20" })
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let writer = MemoryService(directoryURL: directory)
        let amount = Decimal(try #require(vector.cents)) / 100
        let name = try #require(vector.title)
        #expect(await writer.recordPersonAlias(
            counterpartyKey: vector.party, personId: vectors.participantId.uuidString,
            personLabel: name, eventId: vector.id, at: vectors.epoch
        ))
        let reader = MemoryService.readOnly(directoryURL: directory)
        let ids = await reader.personAliasTargets(counterpartyKey: vector.party)
        let credit = MemoryReuse.Credit(splitId: vectors.splitId, participantId: vectors.participantId, name: name, remaining: amount)
        let namesake = MemoryReuse.Credit(splitId: UUID(), participantId: UUID(), name: name, remaining: amount)
        let proposal = MemoryReuse.credit(personIds: ids, amount: amount, candidates: [credit, namesake])
        #expect(proposal?.participantId.uuidString.lowercased() == vector.expected)
        #expect(MemoryReuse.credit(personIds: ids, amount: amount + 1, candidates: [credit]) == nil)
        #expect(MemoryReuse.credit(personIds: ids.union([namesake.participantId.uuidString]), amount: amount,
                                  candidates: [credit, namesake]) == nil)
    }
}
