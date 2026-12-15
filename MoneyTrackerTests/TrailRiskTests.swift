import XCTest
@testable import MoneyTracker

@MainActor
final class TrailRiskTests: XCTestCase {
    private let conto = TrailRisk.Account(id: UUID(), name: "Conto", balance: 800)
    private let risparmi = TrailRisk.Account(id: UUID(), name: "Risparmi", balance: 5000)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome") ?? .current
        return calendar
    }

    private func date(_ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: 12)) ?? Date()
    }

    private func find(_ accounts: [TrailRisk.Account], _ planned: [(TrailRisk.Account, Int, Decimal)]) -> [TrailRisk] {
        TrailRisk.find(accounts: accounts,
                       planned: planned.map { .init(accountID: $0.0.id, date: date($0.1), amount: $0.2) },
                       now: date(14), calendar: calendar)
    }

    func testNothingNegativeNoWarning() {
        XCTAssertTrue(find([conto, risparmi], [(conto, 20, -500)]).isEmpty)
    }

    func testOneAccountNegativeSuggestsTransfer() throws {
        let risks = find([conto, risparmi], [(conto, 20, -1000)])
        let first = try XCTUnwrap(risks.first)
        XCTAssertEqual(first.day, 20)
        XCTAssertNil(first.total)
        XCTAssertEqual(first.account, .init(name: "Conto", balance: -200))
        XCTAssertEqual(first.move, .init(fromID: risparmi.id, fromName: "Risparmi", toID: conto.id, amount: 200))
        XCTAssertEqual(risks.map(\.day), [20, 31])   // resta in rosso a fine mese
    }

    func testDonorShortBeforeTheHoleIsNotProposed() throws {
        let cassa = TrailRisk.Account(id: UUID(), name: "Cassa", balance: 100)
        let risks = find([conto, cassa], [(cassa, 16, -80), (cassa, 18, 200), (conto, 20, -850)])
        XCTAssertNil(try XCTUnwrap(risks.first).move)   // oggi Cassa presterebbe 50, ma il 16 andrebbe sotto
    }

    func testTotalNegativeRecoversWithSalary() throws {
        let risks = find([conto], [(conto, 20, -1000), (conto, 25, 1500)])
        let first = try XCTUnwrap(risks.first)
        XCTAssertEqual(first.total, -200)
        XCTAssertNil(first.move)
        XCTAssertEqual(first.recoveryDay, 25)
        XCTAssertEqual(risks.map(\.day), [20])
    }

    func testAlreadyNegativeAccountThatDoesNotWorsenIsSilent() {
        let debt = TrailRisk.Account(id: UUID(), name: "Carta", balance: -300)
        XCTAssertTrue(find([debt, risparmi], [(risparmi, 20, -100)]).isEmpty)
    }
}
