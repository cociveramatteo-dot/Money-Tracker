import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

/// Export JSON/CSV/PDF e demo delle spese divise (S-80o, progetto §8 «Export», casi 46 e 49).
/// Il vettore JSON è identico a `ExportsTest.splitJsonVectorMatchesIos` su Android (parità di formato).
@MainActor
@Suite("Split export e demo (S-80o)", .serialized)
struct SplitExportTests {
    private static func uuid(_ suffix: String) -> UUID {
        UUID(uuidString: "00000000-0000-0000-0000-0000000000" + suffix)!
    }
    private static func iso(_ s: String) -> Date {
        ISO8601DateFormatter().date(from: s)!
    }

    private static let expenseId = uuid("E1")
    private static let refundId = uuid("E2")
    private static let marcoId = uuid("B1")
    private static let annaId = uuid("B2")

    /// Vettore V1 (§4.7) in modalità custom: cena 80,00, Marco e Anna 26,66 ciascuno, Marco rimborsa 30,00.
    private static func vectorSplit(settleAnna: Bool) -> SplitSnapshot {
        let participants = [
            SplitParticipantSnapshot(id: marcoId, name: "Marco", owed: Decimal(string: "26.66"), order: 0),
            SplitParticipantSnapshot(id: annaId, name: "Anna", owed: Decimal(string: "26.66"),
                                     settledAt: settleAnna ? iso("2026-11-20T11:00:00Z") : nil, order: 1),
        ]
        return SplitSnapshot(
            id: uuid("A1"), expenseTransactionId: expenseId, mode: SplitLimits.modeCustom,
            participantsJSON: SplitParticipantCodec.encode(participants), createdAt: iso("2026-11-09T11:00:00Z")
        )
    }

    private static let vectorPayment = SplitPaymentSnapshot(
        id: uuid("C1"), splitId: uuid("A1"), participantId: marcoId, kind: SplitLimits.paymentKindMoney,
        amount: 30, transactionId: refundId, date: iso("2026-11-12T11:00:00Z"), createdAt: iso("2026-11-12T11:00:00Z")
    )

    private static func vectorIndex() -> SplitIndex {
        SplitIndex.build(
            splits: [vectorSplit(settleAnna: false)],
            payments: [vectorPayment],
            transactions: [
                SplitTxSnapshot(id: expenseId, amount: 80, type: TransactionType.uscita.rawValue, date: iso("2026-11-09T11:00:00Z")),
                SplitTxSnapshot(id: refundId, amount: 30, type: TransactionType.entrata.rawValue, date: iso("2026-11-12T11:00:00Z")),
            ],
            currencyCode: "EUR"
        )
    }

    private struct Wrapper: Codable {
        let splits: [SplitExport.SplitRecord]?
        let splitPayments: [SplitExport.PaymentRecord]?
    }

    /// Stesso encoder di `SettingsView.generateFullExport`.
    private static func encode(_ wrapper: Wrapper) throws -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try #require(String(data: encoder.encode(wrapper), encoding: .utf8))
    }

    // MARK: - JSON

    @Test("Senza spese divise le chiavi nuove sono omesse: il file resta identico a prima")
    func emptyKeysAreOmitted() throws {
        #expect(SplitExport.splitRecords([]) == nil)
        #expect(SplitExport.paymentRecords([]) == nil)
        let json = try Self.encode(Wrapper(splits: nil, splitPayments: nil))
        let object = try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        #expect(object.isEmpty)
    }

    @Test("Vettore JSON condiviso con Android")
    func jsonVectorIsStable() throws {
        let wrapper = Wrapper(
            splits: SplitExport.splitRecords([Self.vectorSplit(settleAnna: true)]),
            splitPayments: SplitExport.paymentRecords([Self.vectorPayment])
        )
        let expected = """
        {
          "splitPayments" : [
            {
              "amount" : 30,
              "createdAt" : "2026-11-12T11:00:00Z",
              "date" : "2026-11-12T11:00:00Z",
              "id" : "00000000-0000-0000-0000-0000000000C1",
              "kind" : "money",
              "participantId" : "00000000-0000-0000-0000-0000000000B1",
              "splitId" : "00000000-0000-0000-0000-0000000000A1",
              "transactionId" : "00000000-0000-0000-0000-0000000000E2"
            }
          ],
          "splits" : [
            {
              "createdAt" : "2026-11-09T11:00:00Z",
              "direction" : "credit",
              "expenseTransactionId" : "00000000-0000-0000-0000-0000000000E1",
              "id" : "00000000-0000-0000-0000-0000000000A1",
              "includeMe" : true,
              "mode" : "custom",
              "participants" : [
                {
                  "id" : "00000000-0000-0000-0000-0000000000B1",
                  "name" : "Marco",
                  "order" : 0,
                  "owed" : 26.66
                },
                {
                  "id" : "00000000-0000-0000-0000-0000000000B2",
                  "name" : "Anna",
                  "order" : 1,
                  "owed" : 26.66,
                  "settledAt" : "2026-11-20T11:00:00Z"
                }
              ],
              "schemaVersion" : 1
            }
          ]
        }
        """
        #expect(try Self.encode(wrapper) == expected)
    }

    @Test("JSON partecipanti rotto: esportato com'è, nessuna perdita")
    func brokenParticipantsKeepRawJSON() throws {
        let broken = SplitSnapshot(id: Self.uuid("A2"), expenseTransactionId: Self.expenseId, participantsJSON: "{rotto")
        let record = try #require(SplitExport.splitRecords([broken])?.first)
        #expect(record.participants == nil)
        #expect(record.participantsJSON == "{rotto")
        let valid = try #require(SplitExport.splitRecords([Self.vectorSplit(settleAnna: false)])?.first)
        #expect(valid.participantsJSON == nil)
        #expect(valid.participants?.map(\.name) == ["Marco", "Anna"])
    }

    @Test("Ordine stabile: split per (createdAt, id), incassi per (date, createdAt, id)")
    func recordsAreSortedDeterministically() throws {
        let late = SplitSnapshot(id: Self.uuid("01"), expenseTransactionId: Self.expenseId, participantsJSON: "[]",
                                 createdAt: Self.iso("2026-11-10T00:00:00Z"))
        let early = SplitSnapshot(id: Self.uuid("02"), expenseTransactionId: Self.expenseId, participantsJSON: "[]",
                                  createdAt: Self.iso("2026-11-01T00:00:00Z"))
        #expect(SplitExport.splitRecords([late, early])?.map(\.id) == [early.id.uuidString, late.id.uuidString])
        let p2 = SplitPaymentSnapshot(id: Self.uuid("D2"), splitId: Self.uuid("A1"), kind: SplitLimits.paymentKindOffset,
                                      amount: 5, date: Self.iso("2026-11-02T00:00:00Z"))
        let p1 = SplitPaymentSnapshot(id: Self.uuid("D1"), splitId: Self.uuid("A1"), kind: SplitLimits.paymentKindOffset,
                                      amount: 5, date: Self.iso("2026-11-02T00:00:00Z"))
        let records = try #require(SplitExport.paymentRecords([p2, p1]))
        #expect(records.map(\.id) == [p1.id.uuidString, p2.id.uuidString])
        #expect(records.allSatisfy { $0.transactionId == nil && $0.participantId == nil })
    }

    // MARK: - CSV

    @Test("CSV: colonne in coda solo con split; spesa divisa → S, rimborso → eccedenza, altro vuoto")
    func csvColumns() {
        let labels = SplitExport.CSVLabels(roleHeader: "Divisione", shareHeader: "Tua quota",
                                           splitExpense: "Spesa divisa", reimbursement: "Rimborso")
        #expect(!SplitExport.hasCSVColumns(.empty))
        let index = Self.vectorIndex()
        #expect(SplitExport.hasCSVColumns(index))
        #expect(SplitExport.csvHeaders(labels) == ["Divisione", "Tua quota"])
        #expect(SplitExport.csvValues(transactionId: Self.expenseId, index: index, labels: labels) == ["Spesa divisa", "26.68"])
        #expect(SplitExport.csvValues(transactionId: Self.refundId, index: index, labels: labels) == ["Rimborso", "3.34"])
        #expect(SplitExport.csvValues(transactionId: UUID(), index: index, labels: labels) == ["", ""])
    }

    @Test("Le etichette CSV sono tradotte in tutte e 7 le lingue")
    func csvLabelsLocalized() throws {
        for language in ["it", "en", "de", "es", "fr", "ja", "zh-Hans"] {
            let url = try #require(Bundle.main.url(forResource: language, withExtension: "lproj"))
            let bundle = try #require(Bundle(url: url))
            for key in ["csv.split_role", "csv.personal_share", "csv.split_role.expense", "csv.split_role.reimbursement",
                        "demo.person.marco", "demo.person.anna", "demo.person.luca",
                        "demo.tx.rimborso_cena", "demo.tx.rimborso_regalo"] {
                let value = bundle.localizedString(forKey: key, value: "§missing§", table: nil)
                #expect(value != "§missing§" && value != key, "\(language): \(key)")
            }
        }
    }

    // MARK: - PDF

    @Test("PDF: crediti da recuperare del mese = C degli split aperti validi")
    func pdfOpenCredit() {
        let index = Self.vectorIndex()
        #expect(SplitExport.openCredit(expenseIds: [Self.expenseId, Self.refundId, Self.expenseId], index: index) == Decimal(string: "26.66"))
        #expect(SplitExport.openCredit(expenseIds: [Self.refundId], index: index) == 0)
        #expect(SplitExport.openCredit(expenseIds: [Self.expenseId], index: .empty) == 0)
    }

    @Test("PDF: senza spese divise l'importo del report è quello del movimento")
    func pdfSnapshotDefaultsToAmount() {
        let plain = PDFTxSnapshot(name: "x", amount: 12, date: Date(), isIncome: false, isDone: true, isTransfer: false, category: "Cibo")
        #expect(plain.countedAmount == nil)
        #expect(plain.reportAmount == 12)
        let split = PDFTxSnapshot(name: "x", amount: 80, date: Date(), isIncome: false, isDone: true, isTransfer: false,
                                  category: "Svago", countedAmount: Decimal(string: "26.68"))
        #expect(split.reportAmount == Decimal(string: "26.68"))
    }

    // MARK: - Demo (caso 49)

    @Test("Demo dell'app: un credito aperto con un incasso e uno saldato")
    func demoSeedsTwoSplits() throws {
        let schema = Schema(versionedSchema: SchemaV4.self)
        let config = ModelConfiguration.isolatedInMemory(schema: schema)
        let container = try ModelContainer(for: schema, configurations: config)
        let context = container.mainContext
        let saved = UserDefaults.standard.object(forKey: "demoSeedVersion")
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: "demoSeedVersion") }
            else { UserDefaults.standard.removeObject(forKey: "demoSeedVersion") }
        }

        // Doppio reset: il secondo deve sostituire i dati del primo, senza doppioni.
        DemoDataSeeder.forceReset(context: context, includeSplits: true)
        DemoDataSeeder.forceReset(context: context, includeSplits: true)
        let transactions = try context.fetch(FetchDescriptor<Transaction>())
        let splits = try context.fetch(FetchDescriptor<Split>())
        let payments = try context.fetch(FetchDescriptor<SplitPayment>())
        // I due movimenti di rimborso si aggiungono al set di base (che `DemoDataSeederTests` verifica a parte).
        #expect(transactions.filter { $0.category == "Altro" && $0.transactionType == .entrata }.count == 2)
        #expect(splits.count == 2)
        #expect(payments.count == 2)

        let index = SplitSnapshotAdapter.buildIndex(splits: splits, payments: payments, transactions: transactions)
        let results = index.resultsBySplitId.values.sorted { $0.expenseAmount < $1.expenseAmount }
        #expect(results.allSatisfy { $0.isValid })
        let dinner = try #require(results.first)
        #expect(dinner.expenseAmount == 80)
        #expect(dinner.status == .open)
        #expect(dinner.openCredit == Decimal(string: "26.66"))
        #expect(dinner.countedExpense == Decimal(string: "26.68"))
        let gift = try #require(results.last)
        #expect(gift.expenseAmount == 240)
        #expect(gift.status == .settled)
        #expect(gift.countedExpense == 120)
        #expect(payments.allSatisfy { p in transactions.contains { $0.id == p.transactionId && $0.isDone } })
    }
}
