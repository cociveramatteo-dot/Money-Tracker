import Foundation
import Testing
@testable import MoneyTracker

/// S-83f1 · Classificazione ed estrazione (§25–§26, casi §32) con il lessico condiviso.
@Suite("BankNotification classificazione S-83f1")
struct BankClassificationVectorsTests {
    private struct Source: Decodable {
        let sourceId: String
        let title: String
        let body: String
    }
    private struct Expected: Decodable {
        let `class`: String
        let notClass: String?
        let outcome: String?
        let direction: String?
        let kind: String?
        let amountCents: Int64?
        let currency: String?
        let noAmount: Bool?
        let amountAmbiguous: Bool?
        let isAmountUpdate: Bool?
        let awaitsSettlement: Bool?
        let last4: String?
        let displayName: String?
        let counterpartyRole: String?
        let rawMerchantContains: String?
        let eventAt: Int64?
        let ownIdentifiers: [String]?
        let suggestsInternalTransfer: Bool?
    }
    private struct Case: Decodable {
        let id: String
        let sourceId: String
        let sourceLabel: String
        let channel: String
        let title: String
        let subtitle: String
        let body: String
        let postedAt: Int64
        let appCurrency: String
        let expected: Expected
        let ignoredFrom: Source?
    }
    private struct File: Decodable {
        let version: Int
        let cases: [Case]
    }

    private func repoRoot() -> URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    }
    private var androidRoot: URL { repoRoot().appendingPathComponent("03_CODICE/bucktrail-android/app/src") }

    private func lexiconFile() throws -> BankLexicon.File {
        let url = repoRoot().appendingPathComponent("MoneyTracker/BankNotifications/Engine/bank-lexicon-v1.json")
        return try JSONDecoder().decode(BankLexicon.File.self, from: Data(contentsOf: url))
    }

    private func envelope(_ sourceId: String, _ title: String, _ body: String,
                          channel: BankNotificationChannel = .androidNotification, label: String = "Banca",
                          postedAt: Int64 = 1_796_047_500) -> BankNotificationEnvelope {
        BankNotificationEnvelope(channel: channel, sourceId: sourceId, sourceLabel: label, title: title,
                                 subtitle: "", body: body, postedAtEpochSeconds: postedAt)
    }

    @Test("Classificazione ed estrazione nei vettori condivisi", arguments: [false, true])
    func sharedCases(profilesEnabled: Bool) throws {
        let lexicon = BankLexicon(file: try lexiconFile())
        let url = repoRoot().appendingPathComponent("MoneyTrackerTests/Fixtures/bank-classification-vectors-v1.json")
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: url))
        #expect(file.cases.count == 38)
        let profiles = profilesEnabled ? BankNotificationEngine.loadBundledProfiles() : []
        if profilesEnabled { #expect(!profiles.isEmpty) }
        for c in file.cases {
            let channel = try #require(BankNotificationChannel(rawValue: c.channel))
            let ignored = Set([c.ignoredFrom.flatMap {
                BankNotificationClassifier.ignoreSignature(envelope: envelope($0.sourceId, $0.title, $0.body))
            }].compactMap { $0 })
            let res = BankNotificationEngine.parse(
                envelope: BankNotificationEnvelope(channel: channel, sourceId: c.sourceId, sourceLabel: c.sourceLabel,
                                                   title: c.title, subtitle: c.subtitle, body: c.body,
                                                   postedAtEpochSeconds: c.postedAt),
                profiles: profiles,
                appCurrency: c.appCurrency,
                ignoredSignatures: ignored,
                lexicon: lexicon
            )
            let e = c.expected
            #expect(res.messageClass.rawValue == e.class, "\(c.id): classe \(res.messageClass.rawValue)")
            if let n = e.notClass { #expect(res.messageClass.rawValue != n, "\(c.id)") }
            if let o = e.outcome { #expect(res.outcome.rawValue == o, "\(c.id): esito \(res.outcome.rawValue)") }
            if let d = e.direction { #expect(res.direction.rawValue == d, "\(c.id): verso \(res.direction.rawValue)") }
            if let k = e.kind { #expect(res.kind.rawValue == k, "\(c.id): tipo \(res.kind.rawValue)") }
            if let a = e.amountCents { #expect(res.amount?.cents == a, "\(c.id): importo \(String(describing: res.amount))") }
            if let cur = e.currency { #expect(res.amount?.currency == cur, "\(c.id)") }
            if e.noAmount == true { #expect(res.amount == nil, "\(c.id): importo inatteso") }
            if let amb = e.amountAmbiguous { #expect(res.amountAmbiguous == amb, "\(c.id): ambiguità") }
            if let upd = e.isAmountUpdate { #expect(res.isAmountUpdate == upd, "\(c.id): aggiornamento") }
            if let wait = e.awaitsSettlement { #expect(res.awaitsSettlement == wait, "\(c.id): attesa") }
            if let l4 = e.last4 { #expect(res.last4 == l4, "\(c.id): identificativo \(res.last4 ?? "nil")") }
            if let name = e.displayName { #expect(res.displayName == name, "\(c.id): titolo «\(res.displayName)»") }
            if let role = e.counterpartyRole { #expect(res.counterpartyRole?.rawValue == role, "\(c.id): ruolo") }
            if let raw = e.rawMerchantContains { #expect(res.rawMerchant?.contains(raw) == true, "\(c.id): grezzo") }
            if let at = e.eventAt { #expect(res.eventAtEpochSeconds == at, "\(c.id): ora \(res.eventAtEpochSeconds)") }
            if let suggestion = e.suggestsInternalTransfer {
                #expect(res.suggestsInternalTransfer == suggestion, "\(c.id): suggerimento di giroconto")
            }
            if let expected = e.ownIdentifiers {
                let evidence = BankAccountEvidence.parse([c.title, c.subtitle, c.body].joined(separator: "\n"),
                                                         kind: res.kind, direction: res.direction, ownTransfer: false)
                #expect(evidence.local.map(\.suffix).sorted() == expected.sorted(), "\(c.id): identificativi propri")
            }
            if res.messageClass == .security { #expect(res.ignoreSignature == nil, "\(c.id): mai segnature di sicurezza") }
        }
    }

    @Test("Ogni voce del lessico ha un esempio che il motore classifica nella sua classe")
    func lexiconEntriesHaveVectors() throws {
        let file = try lexiconFile()
        let lexicon = BankLexicon(file: file)
        let expectedClass: [String: String] = [
            "security": "security", "declined": "declined", "request": "request", "reminder": "reminder",
            "balanceStrong": "balance", "balanceWeak": "balance", "document": "document",
            "marketingStrong": "marketing", "marketingWeak": "marketing", "status": "status", "internal": "internal",
            "movementIn": "movement", "movementOut": "movement", "fee": "movement", "interest": "movement"
        ]
        #expect(Set(file.classes.keys) == Set(expectedClass.keys))
        for (name, entries) in file.classes {
            #expect(!entries.isEmpty, "\(name) vuota")
            for entry in entries {
                let folded = BankTextNormalizer.foldForMatch(
                    BankTextNormalizer.normalizeWorkingText(title: "", subtitle: "", body: entry.s))
                #expect(folded.contains(BankTextNormalizer.foldForMatch(entry.t)), "\(name)/\(entry.t): esempio senza termine")
                let res = BankNotificationEngine.parse(envelope: envelope("lessico", "", entry.s), lexicon: lexicon)
                let wanted = expectedClass[name] ?? ""
                // Un documento con importo diventa «da insegnare» (§25.1).
                let ok = res.messageClass.rawValue == wanted || (name == "document" && res.messageClass == .unknown)
                #expect(ok, "\(name)/\(entry.t): classe \(res.messageClass.rawValue)")
                switch name {
                case "movementIn": #expect(res.direction == .in, "\(entry.t): verso")
                case "movementOut": #expect(res.direction == .out, "\(entry.t): verso")
                case "fee": #expect(res.kind == .fee && res.direction == .out, "\(entry.t): \(res.kind)")
                case "interest": #expect(res.kind == .interest && res.direction == .in, "\(entry.t): \(res.kind)")
                default: break
                }
                if let k = entry.k { #expect(res.kind.rawValue == k, "\(entry.t): tipo \(res.kind.rawValue)") }
            }
        }
        for entry in file.amountRoles["charged"] ?? [] {
            let res = BankNotificationEngine.parse(envelope: envelope("lessico", "", entry.s), lexicon: lexicon)
            #expect(res.amount?.cents == entry.cents && res.amount?.currency == entry.currency,
                    "charged/\(entry.t): \(String(describing: res.amount))")
        }
    }

    @Test("Segnatura «ignora»: cifre e maiuscole variabili, stessa fonte; mai per i codici")
    func ignoreSignature() {
        let a = BankNotificationClassifier.ignoreSignature(envelope: envelope("Revolut", "Novità", "Ciao MARIO: 3 offerte"))
        let b = BankNotificationClassifier.ignoreSignature(envelope: envelope("revolut", "Novità", "Ciao LUIGI: 12 offerte"))
        let other = BankNotificationClassifier.ignoreSignature(envelope: envelope("n26", "Novità", "Ciao MARIO: 3 offerte"))
        #expect(a != nil && a == b)
        #expect(a != other)
        let otp = BankNotificationEngine.parse(
            envelope: envelope("revolut", "", "Codice OTP 123456"),
            ignoredSignatures: [BankNotificationClassifier.ignoreSignature(envelope: envelope("revolut", "", "Codice OTP 999999"))!],
            lexicon: BankLexicon(file: try! lexiconFile())
        )
        #expect(otp.messageClass == .security && otp.outcome == .drop && otp.ignoreSignature == nil)
    }

    @Test("Tipi nuovi: un valore sconosciuto si legge come «unknown»")
    func tolerantKindDecoding() throws {
        let kinds = try JSONDecoder().decode([BankMovementKind].self, from: Data(#"["fee","interest","cashbackFuture"]"#.utf8))
        #expect(kinds == [.fee, .interest, .unknown])
    }

    @Test("Lessico e vettori identici byte per byte su iOS e Android")
    func filesIdenticalOnAndroid() throws {
        let pairs = [
            ("MoneyTracker/BankNotifications/Engine/bank-lexicon-v1.json", "main/assets/bank-lexicon-v1.json"),
            ("MoneyTrackerTests/Fixtures/bank-classification-vectors-v1.json", "test/resources/bank-classification-vectors-v1.json")
        ]
        for (ios, android) in pairs {
            let a = try Data(contentsOf: repoRoot().appendingPathComponent(ios))
            let b = try Data(contentsOf: androidRoot.appendingPathComponent(android))
            #expect(a == b, "\(ios) diverso da Android")
        }
    }
}
