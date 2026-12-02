import XCTest

@MainActor
final class SettingsR04UITests: MoneyTrackerUITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSettingsR04TextsAndNoMonthlyReportLightIT() {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }
        XCUIDevice.shared.appearance = .light
        app = XCUIApplication()
        app.launchArguments = ["--uitesting"]
        app.launch()

        let settings = app.buttons["Impostazioni"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()

        let scroll = app.scrollViews.firstMatch
        let subtitle = app.staticTexts["Budget quasi esaurito, spese fisse da confermare, scadenze obiettivi e soglie di saldo"]
        for _ in 0..<8 where !subtitle.isHittable { scroll.swipeUp() }
        XCTAssertTrue(subtitle.waitForExistence(timeout: 5), "Sottotitolo completo Avvisi automatici non trovato")
        XCTAssertFalse(app.staticTexts["Report mensile PDF"].exists, "Report mensile PDF non deve più esistere")

        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "r04-settings-it-light"
        shot.lifetime = .keepAlways
        add(shot)

        let version = app.staticTexts["settings_appVersion"]
        for _ in 0..<12 where !version.isHittable { scroll.swipeUp() }
        XCTAssertTrue(version.waitForExistence(timeout: 5), "Versione app non trovata in Impostazioni")
        XCTAssertEqual(version.label, "1.1.0 (2)")

        let versionShot = XCTAttachment(screenshot: app.screenshot())
        versionShot.name = "r05-settings-version-it-light"
        versionShot.lifetime = .keepAlways
        add(versionShot)
    }

    func testSettingsR04GermanAXXLDark() {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }
        XCUIDevice.shared.appearance = .dark
        app = XCUIApplication()
        app.launchArguments = [
            "--uitesting",
            "-AppleLanguages", "(de)",
            "-AppleLocale", "de_DE",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL",
        ]
        app.launch()

        let settings = app.buttons["Einstellungen"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()

        let scroll = app.scrollViews.firstMatch
        let autoAlerts = app.staticTexts["Automatische Benachrichtigungen"]
        for _ in 0..<18 where !autoAlerts.isHittable { scroll.swipeUp() }
        XCTAssertTrue(autoAlerts.waitForExistence(timeout: 5), "Automatische Benachrichtigungen non trovato in tedesco AX-XL")
        XCTAssertFalse(app.staticTexts["Monatsbericht PDF"].exists, "Monatsbericht PDF non deve più esistere")

        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "r04-settings-de-axxl-dark"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
