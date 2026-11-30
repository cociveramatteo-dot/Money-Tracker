import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

/// S-88 fase 1: spese divise nel backup v2 (chiavi opzionali `splits`/`splitPayments`, formatVersion 2).
@Suite("Backup v2 con spese divise (S-88)", .serialized) @MainActor
struct BackupExportSplitsS88Tests {
    private static func uuid(_ suffix: String) -> UUID {
        UUID(uuidString: "00000000-0000-0000-0000-0000000000" + suffix)!
    }
    private static func iso(_ s: String) -> Date {
        ISO8601DateFormatter().date(from: s)!
    }

    private static let split = SplitSnapshot(
        id: uuid("A1"), expenseTransactionId: uuid("E1"), mode: SplitLimits.modeCustom,
        participantsJSON: SplitParticipantCodec.encode([
            SplitParticipantSnapshot(id: uuid("B1"), name: "Marco", owed: Decimal(string: "33.33"), order: 0),
        ]),
        createdAt: iso("2026-11-09T11:00:00Z")
    )
    private static let brokenSplit = SplitSnapshot(
        id: uuid("A2"), expenseTransactionId: uuid("E2"), participantsJSON: "{rotto",
        archivedAt: iso("2026-11-15T08:00:00Z"), createdAt: iso("2026-11-10T11:00:00Z")
    )
    private static let payment = SplitPaymentSnapshot(
        id: uuid("C1"), splitId: uuid("A1"), participantId: uuid("B1"), kind: SplitLimits.paymentKindMoney,
        amount: Decimal(string: "0.01")!, transactionId: uuid("E3"),
        date: iso("2026-11-12T11:00:00Z"), createdAt: iso("2026-11-12T11:00:00Z")
    )
    private static let offset = SplitPaymentSnapshot(
        id: uuid("C2"), splitId: uuid("A1"), kind: SplitLimits.paymentKindOffset,
        amount: Decimal(string: "33.32")!, date: iso("2026-11-13T11:00:00Z"), createdAt: iso("2026-11-13T11:00:00Z")
    )

    private static func decode(_ json: String) throws -> BackupExport {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(BackupExport.self, from: Data(json.utf8))
    }

    @Test("Senza spese divise: chiavi omesse, testo identico a un'istantanea senza campi split")
    func emptySplitsAreOmitted() throws {
        let now = Self.iso("2026-11-30T10:00:00Z")
        let base = ImportAppSnapshot(userEmail: "a@example.test", currencyCode: "EUR")
        let json = try BackupExport.encode(BackupExport(snapshot: base, exportedAt: now))
        #expect(!json.contains("\"splits\""))
        #expect(!json.contains("\"splitPayments\""))
        #expect(json.contains("\"formatVersion\" : 2"))
        let empty = ImportAppSnapshot(splits: [], splitPayments: [], userEmail: "a@example.test", currencyCode: "EUR")
        #expect(try BackupExport.encode(BackupExport(snapshot: empty, exportedAt: now)) == json)
    }

    @Test("Con spese divise: record di SplitExport, formatVersion 2, round-trip esatto")
    func splitsRoundTrip() throws {
        let snapshot = ImportAppSnapshot(
            splits: [Self.brokenSplit, Self.split], splitPayments: [Self.offset, Self.payment],
            userEmail: nil, currencyCode: "EUR"
        )
        let backup = BackupExport(snapshot: snapshot, exportedAt: Self.iso("2026-11-30T10:00:00Z"))
        #expect(backup.formatVersion == 2)
        #expect(backup.splits == SplitExport.splitRecords([Self.split, Self.brokenSplit]))
        #expect(backup.splitPayments == SplitExport.paymentRecords([Self.payment, Self.offset]))
        #expect(backup.splits?.map(\.id) == [Self.split.id.uuidString, Self.brokenSplit.id.uuidString])
        #expect(backup.splits?.last?.participantsJSON == "{rotto")

        let json = try BackupExport.encode(backup)
        #expect(json.contains("\"amount\" : 0.01"))
        #expect(json.contains("\"owed\" : 33.33"))
        let decoded = try Self.decode(json)
        #expect(decoded == backup)
        #expect(try BackupExport.encode(decoded) == json)
    }

    @Test("Backup automatico: l'istantanea dell'app legge split e incassi; export da Impostazioni uguale")
    func appSnapshotIncludesSplits() async throws {
        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext
        let saved = UserDefaults.standard.object(forKey: "demoSeedVersion")
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: "demoSeedVersion") }
            else { UserDefaults.standard.removeObject(forKey: "demoSeedVersion") }
        }
        DemoDataSeeder.forceReset(context: context, includeSplits: true)
        try context.save()
        let splits = try context.fetch(FetchDescriptor<Split>())
        let payments = try context.fetch(FetchDescriptor<SplitPayment>())
        #expect(!splits.isEmpty && !payments.isEmpty)

        let actor = ImportStoreActor(modelContainer: container)
        let snapshot = try await actor.makeAppSnapshot(userEmail: nil, currencyCode: "EUR")
        #expect(Set(snapshot.splits) == Set(splits.map(SplitSnapshotAdapter.snapshot(of:))))
        #expect(Set(snapshot.splitPayments) == Set(payments.map(SplitSnapshotAdapter.snapshot(of:))))

        let now = Self.iso("2026-11-30T10:00:00Z")
        let auto = BackupExport(snapshot: snapshot, exportedAt: now)
        let manual = BackupExport(
            accounts: try context.fetch(FetchDescriptor<Account>()),
            categories: try context.fetch(FetchDescriptor<MoneyTracker.Category>()),
            transactions: try context.fetch(FetchDescriptor<Transaction>()),
            recurringRules: try context.fetch(FetchDescriptor<RecurringRule>()),
            budgets: try context.fetch(FetchDescriptor<Budget>()),
            goals: try context.fetch(FetchDescriptor<Goal>()),
            splits: splits, splitPayments: payments,
            exportedAt: now, userEmail: nil, currencyCode: "EUR"
        )
        #expect(auto.splits == manual.splits)
        #expect(auto.splitPayments == manual.splitPayments)
        #expect(auto.splits?.count == splits.count)
    }

    @Test("Contenitore senza modelli split: istantanea senza divisioni, nessun errore")
    func olderSchemaHasNoSplits() async throws {
        let schema = Schema(versionedSchema: SchemaV3.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let snapshot = try await ImportStoreActor(modelContainer: container).makeAppSnapshot(userEmail: nil, currencyCode: "EUR")
        #expect(snapshot.splits.isEmpty && snapshot.splitPayments.isEmpty)
        let json = try BackupExport.encode(BackupExport(snapshot: snapshot, exportedAt: Self.iso("2026-11-30T10:00:00Z")))
        #expect(!json.contains("\"splits\""))
    }
}
