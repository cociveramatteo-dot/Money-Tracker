import XCTest
@testable import MoneyTracker

@MainActor
final class TrailStopTests: XCTestCase {
    private func trail(day: Int) -> BalanceTrail {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome") ?? .current
        func date(_ d: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: d, hour: 12)) ?? Date() }
        return BalanceTrail.make(currentBalance: 1000, entries: [
            .init(date: date(20), signedAmount: -100, isDone: false),
            .init(date: date(20), signedAmount: -50, isDone: false),
            .init(date: date(27), signedAmount: -10, isDone: false),
        ], now: date(day), calendar: calendar)
    }

    func testStopsAreTodayPlannedDaysAndMonthEndWithCredits() {
        let stops = TrailStop.all(of: trail(day: 14), credits: 30)
        XCTAssertEqual(stops.map(\.day), [14, 20, 27, 31])
        XCTAssertEqual(stops.map(\.balance), [1000, 850, 840, 870])
    }

    func testTapPicksTheNearestPoint() {
        let trail = trail(day: 14)
        let layout = TrailLayout(trail: trail, size: CGSize(width: 324, height: 56))
        let stops = TrailStop.all(of: trail, credits: 0)
        XCTAssertNil(TrailStop.nearest(to: 40, in: stops, layout: layout))
        XCTAssertEqual(TrailStop.nearest(to: layout.x(day: 19), in: stops, layout: layout)?.day, 20)
        XCTAssertEqual(TrailStop.nearest(to: layout.x(day: 15), in: stops, layout: layout)?.day, 14)
    }

    func testFingerSticksToTheLastReachedPoint() {
        let trail = trail(day: 14)
        let layout = TrailLayout(trail: trail, size: CGSize(width: 324, height: 56))   // 10 pt al giorno
        let stops = TrailStop.all(of: trail, credits: 0)
        XCTAssertNil(TrailStop.reached(by: 60, in: stops, layout: layout))             // nel passato
        XCTAssertEqual(TrailStop.reached(by: layout.x(day: 14), in: stops, layout: layout)?.day, 14)
        XCTAssertEqual(TrailStop.reached(by: layout.x(day: 24), in: stops, layout: layout)?.day, 20)
        XCTAssertEqual(TrailStop.reached(by: 324, in: stops, layout: layout)?.day, 31)
    }
}
