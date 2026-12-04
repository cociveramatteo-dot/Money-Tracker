import XCTest

final class SiriBalanceShortcutUITests: MoneyTrackerUITestCase {
    @MainActor
    func testBalanceImportIsBesideTheSiriPhrase() {
        checkBalanceImport(language: "it", settings: "Impostazioni", size: "UICTContentSizeCategoryL")
    }

    @MainActor
    func testBalanceImportStaysBesideThePhraseWithLargeText() {
        checkBalanceImport(language: "de", settings: "Einstellungen", size: "UICTContentSizeCategoryAccessibilityXL")
    }

    @MainActor
    private func checkBalanceImport(language: String, settings: String, size: String) {
        app = XCUIApplication()
        app.launchArguments = [
            "--uitesting", "-AppleLanguages", "(\(language))", "-AppleLocale", language,
            "-UIPreferredContentSizeCategoryName", size,
        ]
        app.launch()
        let settingsButton = app.buttons[settings].firstMatch
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 10))
        settingsButton.tap()

        let siri = app.buttons["btn_automationSiri"]
        let scroll = app.scrollViews.firstMatch
        for _ in 0..<18 where !siri.isHittable { scroll.swipeUp() }
        siri.tap()

        let button = app.buttons["btn_siriAddBalanceShortcut"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        for _ in 0..<6 where !button.isHittable { scroll.swipeUp() }
        let phrase = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "Bilancio Sentiero")
        ).firstMatch
        XCTAssertTrue(phrase.exists)
        XCTAssertTrue(button.isHittable)
        XCTAssertGreaterThanOrEqual(button.frame.width, 44)
        XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        XCTAssertGreaterThanOrEqual(button.frame.minX, phrase.frame.maxX)
        XCTAssertGreaterThan(button.frame.maxY, phrase.frame.minY)
        XCTAssertLessThan(button.frame.minY, phrase.frame.maxY)

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "siri-balance-shortcut-\(language)"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
