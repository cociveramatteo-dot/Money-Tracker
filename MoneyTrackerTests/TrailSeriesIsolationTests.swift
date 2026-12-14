import XCTest
@testable import MoneyTracker

/// SwiftUI interpola il sentiero fuori dal filo principale: `TrailSeries` deve poterci stare,
/// altrimenti l'app si chiude appena la curva cambia.
final class TrailSeriesIsolationTests: XCTestCase {
    func testArithmeticRunsOffTheMainActor() async {
        let values = await Task.detached { () -> [Double] in
            var series = TrailSeries(values: [1, 2]) + TrailSeries(values: [1, 1, 1])
            series.scale(by: 2)
            return series.values
        }.value
        XCTAssertEqual(values, [4, 6, 2])
    }
}
