import Foundation
import Testing

struct StatisticsPolishLocalizationTests {
    @Test(arguments: ["it", "en", "de", "es", "fr", "ja", "zh-Hans"])
    func trendRangeAndVoiceOverPreserveAllValues(language: String) throws {
        let path = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("MoneyTracker/\(language).lproj/Localizable.strings")
        let strings = try #require(NSDictionary(contentsOf: path) as? [String: String])
        let range = try #require(strings["statistics_range_months"])
        let summary = try #require(strings["statistiche_riepilogo_mese"])
        #expect(range.contains("%lld"))
        for index in 1...3 {
            #expect(summary.contains("%\(index)$@"))
        }
        let line = String(format: summary, "December", "€12", "€4")
        #expect(line.contains("December"))
        #expect(line.contains("€12"))
        #expect(line.contains("€4"))
    }
}
