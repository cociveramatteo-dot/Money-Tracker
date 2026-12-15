import XCTest

/// Selezioni e veli (15/12): si esce toccando un punto qualsiasi, e il velo copre tutto lo schermo.
final class OutsideTapUITests: MoneyTrackerUITestCase {
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"]
        app.launch()
        XCTAssertTrue(app.buttons["tab_home"].waitForExistence(timeout: 30))
        return app
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }

    func testMonthSelectionClosesOnTapElsewhere() {
        let app = launch()
        app.buttons["tab_statistiche"].tap()
        let categories = app.staticTexts["statistics_categories_month"]
        XCTAssertFalse(categories.exists)
        sleep(1)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.32, dy: 0.46)).tap()
        XCTAssertTrue(categories.waitForExistence(timeout: 3), "Il tocco sulla barra non sceglie il mese")
        attach(app, "mese-scelto")
        // Un punto qualsiasi: il titolo della pagina.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.13)).tap()
        XCTAssertTrue(categories.waitForNonExistence(timeout: 3), "Il mese resta scelto toccando altrove")
    }

    func testTrailBubbleAndPanelCloseOnTapElsewhere() {
        let app = launch()
        sleep(2)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.60, dy: 0.377)).tap()
        sleep(1)
        attach(app, "nuvoletta")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.66)).tap()
        sleep(1)
        attach(app, "nuvoletta-chiusa")

        app.buttons["tab_home"].press(forDuration: 1.4)
        let dismiss = app.buttons["shortcutPanelDismiss"]
        XCTAssertTrue(dismiss.waitForExistence(timeout: 3))
        sleep(1)
        attach(app, "pannello")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
        XCTAssertTrue(dismiss.waitForNonExistence(timeout: 3))
    }
}
