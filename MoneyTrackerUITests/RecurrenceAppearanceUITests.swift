import XCTest

/// Visual evidence for S-18; existing functional UI tests remain unchanged.
final class RecurrenceAppearanceUITests: MoneyTrackerUITestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    private func captureAppearance(language: String, style: String, size: String = "UICTContentSizeCategoryL") {
        app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-AppleLanguages", "(\(language))", "-AppleLocale", language,
                               "-UIPreferredContentSizeCategoryName", size]
        app.launch()
        goToTab("Movimenti")
        openTransactionsSection("Ricorrenti")
        let next = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "editRecurrence_")).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        saveCapture("S18-\(language)-\(style)-\(size)-series")
        next.tap()
        XCTAssertTrue(app.buttons["recurrence_scope"].waitForExistence(timeout: 5))
        app.buttons[language == "de" ? "Abbrechen" : "Annulla"].tap()
        app.buttons["btn_monthPicker"].tap()
        app.buttons[language == "de" ? "Nächster Monat" : "Mese successivo"].tap()
        saveCapture("S18-\(language)-\(style)-\(size)-virtual")
        app.terminate()
    }

    @MainActor
    func testTerminationAlertGermanDarkAccessibilityXL() {
        let previous = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = previous }
        XCUIDevice.shared.appearance = .dark
        app = XCUIApplication()
        app.launchArguments = [
            "--uitesting", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL",
        ]
        app.launch()
        goToTab("Movimenti")
        openTransactionsSection("Ricorrenti")
        let series = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "editRecurrence_")).firstMatch
        XCTAssertTrue(series.waitForExistence(timeout: 5))
        series.tap()
        let end = app.buttons["btn_terminateAfter"]
        for _ in 0..<8 where !end.isHittable { app.swipeUp() }
        XCTAssertTrue(end.isHittable)
        end.tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.buttons["btn_confirmDeleteRecurrence"].waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts["Löschen"].exists)
        saveCapture("r28-terminate-after-de-dark-axxl")
        alert.buttons["Abbrechen"].tap()
        XCTAssertTrue(app.navigationBars["Wiederholung"].waitForExistence(timeout: 5))
    }

    @MainActor private func saveCapture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor func testLight() { captureAppearance(language: "it", style: "Light") }
    // Run separately after `xcrun simctl ui <device> appearance dark`; launch defaults do not override system appearance.
    @MainActor func testDark() { captureAppearance(language: "it", style: "Dark") }
    @MainActor func testExtraLarge() { captureAppearance(language: "it", style: "Light", size: "UICTContentSizeCategoryXL") }
    @MainActor func testGerman() { captureAppearance(language: "de", style: "Light") }
}
