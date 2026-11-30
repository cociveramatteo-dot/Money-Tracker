import Foundation
import Testing
@testable import MoneyTracker

/// S-88b: correzioni del collaudo su import delle spese divise. La fixture `backup-v2-splits-s88b.json`
/// è identica su Android (stessi esiti attesi).
@Suite("Import spese divise · correzioni S-88b")
struct ImportSplitsS88bTests {

    private static func uuid(_ s: String) -> UUID { UUID(uuidString: s)! }
    private static let e1 = uuid("E0000000-0000-4000-8000-000000000001")
    private static let e2 = uuid("E0000000-0000-4000-8000-000000000002")
    private static let s1 = uuid("5A000000-0000-4000-8000-000000000001")
    private static let s2 = uuid("5A000000-0000-4000-8000-000000000002")
    private static let c1 = uuid("CA000000-0000-4000-8000-000000000001")

    private static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private func read(_ name: String) throws -> ImportFile {
        let data = try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/import/\(name)"))
        return try ImportReader.read(data: data, timeZone: TimeZone(identifier: "UTC")!)
    }

    private static func fileWithSplit(participantsJSON: String) -> Data {
        let split: [String: Any] = [
            "id": "5A000000-0000-4000-8000-000000000001",
            "expenseTransactionId": "E0000000-0000-4000-8000-000000000001",
            "direction": "credit", "schemaVersion": 1, "mode": "equal", "includeMe": true,
            "participantsJSON": participantsJSON,
            "createdAt": "2026-11-09T19:05:00Z",
        ]
        let root: [String: Any] = [
            "formatVersion": 2, "exportedAt": "2026-11-30T10:00:00Z", "transactions": [], "splits": [split],
        ]
        return (try? JSONSerialization.data(withJSONObject: root)) ?? Data()
    }

    // MARK: - M1

    @Test("Sostituisci: due divisioni sulla stessa spesa → una creata, l'altra saltata con avviso")
    func replaceRejectsSecondSplitOnSameExpense() throws {
        let plan = try ImportPlanner.plan(file: try read("backup-v2-splits-s88b.json"), app: ImportAppSnapshot(),
                                          options: ImportOptions(mode: .replace), calendar: Self.utc)
        #expect(plan.splitsToCreate.map(\.id) == [Self.s1])
        #expect(!plan.splitsToCreate.contains { $0.id == Self.s2 })
        #expect(plan.warnings.contains(.splitsSkipped(count: 1)))
        #expect(plan.splitPaymentsToCreate.map(\.id) == [Self.c1])
        let result = ImportPlanner.applying(plan, to: ImportAppSnapshot())
        #expect(result.splits.filter { $0.expenseTransactionId == Self.e1 }.count == 1)
    }

    // MARK: - M2

    @Test("Sostituisci: divisione spostata su una spesa che resta → aggiornata, non cancellata, incassi conservati")
    func replaceKeepsSplitMovedToSurvivingExpense() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let onA = SplitSnapshot(id: Self.s1, expenseTransactionId: Self.e1, participantsJSON: "[]")
        let onB = SplitSnapshot(id: Self.s1, expenseTransactionId: Self.e2, participantsJSON: "[]")
        let payment = SplitPaymentSnapshot(id: Self.c1, splitId: Self.s1, kind: SplitLimits.paymentKindOffset,
                                           amount: 5, date: date)
        let plan = ImportPlanner.planSplits(
            fileSplits: [onB], filePayments: [payment], appSplits: [onA], appPayments: [payment],
            resultingTransactionIds: [Self.e2], deletedTransactionIds: [Self.e1],
            mode: .replace, conflictResolution: .keepApp
        )
        #expect(plan.splitsToUpdate == [onB])
        #expect(plan.splitsToDelete.isEmpty)
        #expect(plan.paymentsToDelete.isEmpty)
        #expect(plan.alreadyPresentPayments == 1)
    }

    // MARK: - L1/B3

    @Test("Lettore: participantsJSON oltre 64 KiB rifiutato, sotto il limite accettato")
    func readerRejectsOversizedParticipantsJSON() throws {
        let big = String(repeating: "a", count: SplitLimits.maxParticipantsJSONBytes + 1)
        let rejected = try ImportReader.read(data: Self.fileWithSplit(participantsJSON: big))
        #expect(rejected.splits.isEmpty)
        #expect(rejected.invalidRows == [ImportInvalidRow(entity: .split, index: 0, reason: .invalidFields)])

        // Limite in byte UTF-8: 22.000 «€» (3 byte ciascuno) superano 64 KiB pur essendo pochi caratteri.
        let wide = String(repeating: "€", count: 22_000)
        #expect(try ImportReader.read(data: Self.fileWithSplit(participantsJSON: wide)).splits.isEmpty)

        let ok = String(repeating: "a", count: SplitLimits.maxParticipantsJSONBytes)
        #expect(try ImportReader.read(data: Self.fileWithSplit(participantsJSON: ok)).splits.count == 1)
    }

    @Test("Lettore: nomi dei partecipanti oltre 40 caratteri troncati come nell'editor")
    func readerTruncatesParticipantNames() throws {
        let file = try read("backup-v2-splits-s88b.json")
        let split = try #require(file.splits.first { $0.id == Self.s1 })
        let participant = try #require(SplitParticipantCodec.decode(split.participantsJSON)?.first)
        #expect(participant.name == "Bartolomeo Massimiliano Ferdinando Rossi")
        #expect(participant.name.count == SplitLimits.maxParticipantNameLength)
    }

    // MARK: - B2

    @Test("Lettore: importi 1e-200 e a 45 cifre rifiutati come su Android")
    func readerRejectsExtremeDecimals() throws {
        let file = try read("backup-v2-splits-s88b.json")
        #expect(file.splitPayments.map(\.id) == [Self.c1])
        #expect(Set(file.invalidRows) == [
            ImportInvalidRow(entity: .splitPayment, index: 1, reason: .invalidAmount),
            ImportInvalidRow(entity: .splitPayment, index: 2, reason: .invalidAmount),
        ])
        #expect(ImportReader.parseSplitAmount(.number("0.000001")) == Decimal(string: "0.000001"))
        #expect(ImportReader.parseSplitAmount(.number("0.0000009")) == nil)
        #expect(ImportReader.parseSplitAmount(.number("0")) == 0)
        #expect(ImportReader.parseSplitAmount(.string("12345678901234567890123456789012345678")) != nil)
        #expect(ImportReader.parseSplitAmount(.string("123456789012345678901234567890123456789")) == nil)
    }
}
