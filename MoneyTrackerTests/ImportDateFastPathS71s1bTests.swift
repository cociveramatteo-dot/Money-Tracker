import Foundation
import Testing
@testable import MoneyTracker

/// S-71s1b: il lettore veloce delle date deve dare esattamente lo stesso risultato di `ISO8601DateFormatter`
/// (quando risponde) e lasciare ai formatter tutto ciò che non riconosce.
@Suite("Import date fast path S-71s1b")
struct ImportDateFastPathS71s1bTests {
    private let plain: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()
    private let fractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private func formatterDate(_ raw: String) -> Date? {
        plain.date(from: raw) ?? fractional.date(from: raw)
    }

    private func string(_ seconds: Int, offsetMinutes: Int?) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        if let offsetMinutes {
            formatter.timeZone = TimeZone(secondsFromGMT: offsetMinutes * 60)
        }
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(seconds)))
    }

    @Test func matchesFormatterOnGeneratedDates() {
        var generator = SystemRandomNumberGenerator()
        let low = -2_208_988_800 // 1900-01-01
        let high = 7_258_118_399 // 2199-12-31
        let offsets: [Int?] = [nil, 0, 60, 120, -300, 330, 345, -570, 840, -720]
        for index in 0..<1_000 {
            let seconds = Int.random(in: low...high, using: &generator)
            let raw = string(seconds, offsetMinutes: offsets[index % offsets.count])
            let fast = ImportReader.parseStrictInternetDate(raw)
            #expect(fast != nil, "forma valida non riconosciuta: \(raw)")
            #expect(fast == formatterDate(raw), "diverso da ISO8601DateFormatter: \(raw)")
            #expect(fast == Date(timeIntervalSince1970: TimeInterval(seconds)))
        }
    }

    @Test func matchesFormatterOnEdgeCases() {
        let valid = [
            "1970-01-01T00:00:00Z", "2000-02-29T23:59:59Z", "2024-02-29T12:00:00+01:00",
            "2100-12-31T23:59:59-00:00", "1999-12-31T23:59:59+14:00", "2016-03-27T02:30:00+02:00",
            "1900-01-01T00:00:00Z", "2199-12-31T23:59:59Z", "2096-02-29T00:00:00-12:00"
        ]
        for raw in valid {
            let fast = ImportReader.parseStrictInternetDate(raw)
            #expect(fast != nil, "\(raw)")
            #expect(fast == formatterDate(raw), "\(raw)")
        }
    }

    @Test func leavesEverythingElseToTheFormatter() {
        let other = [
            "", "2016-01-01", "2016-01-01T00:00:00", "2016-01-01T00:00:00.123Z", "2016-01-01t00:00:00Z",
            "2016-01-01T00:00:00z", "2016-01-01 00:00:00Z", "2016-01-01T00:00:00+0100", "2016-02-30T00:00:00Z",
            "2100-02-29T00:00:00Z", "2016-13-01T00:00:00Z", "2016-00-10T00:00:00Z", "2016-01-00T00:00:00Z",
            "2016-01-01T24:00:00Z", "2016-01-01T00:60:00Z", "2016-12-31T23:59:60Z", "1899-12-31T23:59:59Z",
            "2200-01-01T00:00:00Z", "2016-01-01T00:00:00+15:00", "2016-01-01T00:00:00+01:60", "２016-01-01T00:00:00Z",
            "-016-01-01T00:00:00Z", "2016-01-01T00:00:00+01:00x", "2016/01/01T00:00:00Z"
        ]
        for raw in other {
            #expect(ImportReader.parseStrictInternetDate(raw) == nil, "\(raw)")
        }
    }
}
