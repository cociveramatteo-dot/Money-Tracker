import Foundation
import Testing
@testable import MoneyTracker

/// QA-004 (2026-12-10): una sola regola di arrotondamento per i soldi, «da 5 in su» (half-up, `.plain`).
/// L'importo digitato (`Decimal.parseAmount`) la rispettava; quello dettato a Siri (`Decimal(roundedFromDouble:)`)
/// passava da `%.2f`, che arrotonda al pari: 0,125 → 0,12 invece di 0,13.
@Suite("QA · arrotondamento dei soldi: una sola regola")
@MainActor
struct MoneyRoundingTests {
    @Test("Casi noti: Siri e tastiera danno lo stesso importo")
    func knownCases() {
        let cases: [(Double, String)] = [
            (0.125, "0.13"), (2.675, "2.68"), (1.005, "1.01"), (0.005, "0.01"), (19.99, "19.99"),
            (-2.675, "-2.68"), (-0.125, "-0.13"), (1_234_567.895, "1234567.9"), (0.004, "0"), (0, "0"),
        ]
        for (value, expected) in cases {
            let dec = Decimal(roundedFromDouble: value)
            #expect(dec == Decimal(string: expected, locale: Locale(identifier: "en_US_POSIX")), "\(value) → \(dec), atteso \(expected)")
        }
    }

    @Test("Su 20.000 importi con tre decimali, digitato e dettato coincidono sempre")
    func typedAndSpokenAgree() {
        var disagreements: [String] = []
        for n in 0..<20_000 {
            let text = String(format: "%d.%03d", n / 1000, n % 1000)
            guard let typed = Decimal.parseAmount(text), let double = Double(text) else { continue }
            let spoken = Decimal(roundedFromDouble: double)
            if typed != spoken { disagreements.append("\(text): digitato \(typed) ≠ dettato \(spoken)") }
        }
        #expect(disagreements.isEmpty, "\(disagreements.count) casi incoerenti, primi: \(disagreements.prefix(5))")
    }

    @Test("Valori estremi non producono NaN né crash")
    func extremes() {
        for value in [1e-9, 1e9, 999_999_999.995, 0.1 + 0.2, 100.0 / 3.0] {
            let dec = Decimal(roundedFromDouble: value)
            #expect(!dec.isNaN)
            var scaled = dec * 100
            var rounded = Decimal()
            NSDecimalRound(&rounded, &scaled, 0, .plain)
            #expect(rounded == scaled, "\(value) → \(dec) ha più di 2 decimali")
        }
    }
}

/// La stessa regola vale anche per ciò che si vede: medie e percentuali non si arrotondano «al pari».
@Suite("QA · arrotondamento in visualizzazione")
@MainActor
struct DisplayRoundingTests {
    @Test("Importi: 12,345 € si mostra 12,35 € (da 5 in su), anche negativo")
    func currencyDisplay() {
        let positive = Decimal(string: "12.345")!.currencyFormatted
        let negative = Decimal(string: "-12.345")!.currencyFormatted
        #expect(positive.contains("12,35") || positive.contains("12.35"), "\(positive)")
        #expect(negative.contains("12,35") || negative.contains("12.35"), "\(negative)")
        let even = Decimal(string: "0.125")!.currencyFormatted
        #expect(even.contains("0,13") || even.contains("0.13"), "\(even)")
    }

    @Test("Percentuali intere: 12,5% → 13%, 0,5% → 1%, 37,5% → 38%")
    func wholePercent() {
        #expect(PercentFormatting.whole(0.125) == "13%")
        #expect(PercentFormatting.whole(0.005) == "1%")
        #expect(PercentFormatting.whole(0.375) == "38%")
        #expect(PercentFormatting.whole(0) == "0%")
        #expect(PercentFormatting.whole(1.5) == "150%")
        #expect(PercentFormatting.whole(-0.125) == "-13%")
    }
}
