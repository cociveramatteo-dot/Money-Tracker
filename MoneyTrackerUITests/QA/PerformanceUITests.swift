import XCTest

/// QA Fase 3 · misure di avvio, scorrimento, cambio schermata e memoria (2026-12-10).
/// Ogni test stampa una riga `QA-PERF …` letta da QA/BASELINE.md. Su simulatore (Mac) i numeri sono migliori di un
/// iPhone di fascia media: servono per scoprire degradi con i volumi e per confrontare prima/dopo, non come valore assoluto.
final class PerformanceUITests: XCTestCase {
    private func launch(years: Int?, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting"] + (years.map { ["-QABulkYears", "\($0)"] } ?? []) + extra
        return app
    }

    private func report(_ name: String, _ value: String) {
        print("QA-PERF \(name) \(value)")
        let attachment = XCTAttachment(string: "QA-PERF \(name) \(value)")
        attachment.name = "QA-PERF-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    override func setUpWithError() throws { continueAfterFailure = false }

    func testColdLaunchSmallDataset() throws {
        let options = XCTMeasureOptions(); options.iterationCount = 5
        measure(metrics: [XCTApplicationLaunchMetric()], options: options) {
            launch(years: nil).launch()
        }
    }

    func testTimeToHomeWithThreeYears() throws {
        let app = launch(years: 3)
        let t0 = Date()
        app.launch()
        XCTAssertTrue(app.buttons["tab_home"].waitForExistence(timeout: 60), "Home non raggiunta con 3 anni di dati")
        report("tempo-fino-alla-home-3-anni(include generazione dati di prova)", String(format: "%.2fs", Date().timeIntervalSince(t0)))
    }

    func testMovementsScrollHitchesWithThreeYears() throws {
        let app = launch(years: 3)
        app.launch()
        XCTAssertTrue(app.buttons["tab_movimenti"].waitForExistence(timeout: 60))
        app.buttons["tab_movimenti"].tap()
        let options = XCTMeasureOptions(); options.iterationCount = 3
        measure(metrics: [XCTHitchMetric(application: app), XCTClockMetric(), XCTMemoryMetric(application: app)], options: options) {
            for _ in 0..<4 { app.swipeUp(velocity: .fast) }
            for _ in 0..<4 { app.swipeDown(velocity: .fast) }
        }
    }

    func testTabSwitchingWithThreeYears() throws {
        let app = launch(years: 3)
        app.launch()
        XCTAssertTrue(app.buttons["tab_home"].waitForExistence(timeout: 60))
        let tabs = ["tab_movimenti", "tab_statistiche", "tab_pianifica", "tab_conti", "tab_home"]
        var timings: [String: Double] = [:]
        for id in tabs {
            let button = app.buttons[id]
            XCTAssertTrue(button.waitForExistence(timeout: 10), "\(id) assente")
            let t0 = Date()
            button.tap()
            _ = app.staticTexts.firstMatch.waitForExistence(timeout: 10)
            timings[id] = Date().timeIntervalSince(t0)
        }
        report("cambio-scheda-3-anni", timings.sorted { $0.key < $1.key }.map { "\($0.key)=\(String(format: "%.2f", $0.value))s" }.joined(separator: " "))
        XCTAssertLessThan(timings.values.max() ?? 0, 5, "una scheda ha impiegato troppo con 3 anni di dati")
    }

    func testMemoryAfterNavigationLoopsWithThreeYears() throws {
        let app = launch(years: 3)
        app.launch()
        XCTAssertTrue(app.buttons["tab_home"].waitForExistence(timeout: 60))
        let options = XCTMeasureOptions(); options.iterationCount = 3
        measure(metrics: [XCTMemoryMetric(application: app)], options: options) {
            for _ in 0..<10 {
                for id in ["tab_movimenti", "tab_statistiche", "tab_pianifica", "tab_conti", "tab_home"] { app.buttons[id].tap() }
            }
        }
    }
}
