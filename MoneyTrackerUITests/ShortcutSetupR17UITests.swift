import XCTest

final class ShortcutSetupR17UITests: MoneyTrackerUITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testBackTapAndBankGuideInItalianLight() {
        checkGuides(language: "it", locale: "it_IT", settings: "Impostazioni", close: "Chiudi", darkXL: false)
    }

    @MainActor
    func testBackTapAndBankGuideInGermanDarkXL() {
        checkGuides(language: "de", locale: "de_DE", settings: "Einstellungen", close: "Schließen", darkXL: true)
    }

    @MainActor
    private func checkGuides(language: String, locale: String, settings: String, close: String, darkXL: Bool) {
        let previous = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = previous }
        XCUIDevice.shared.appearance = darkXL ? .dark : .light
        app = XCUIApplication()
        app.launchArguments = [
            "--uitesting", "-AppleLanguages", "(\(language))", "-AppleLocale", locale,
            "-UIPreferredContentSizeCategoryName",
            darkXL ? "UICTContentSizeCategoryAccessibilityLarge" : "UICTContentSizeCategoryL",
        ]
        app.launch()
        let settingsButton = app.buttons[settings].firstMatch
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 8))
        settingsButton.tap()

        let backTapButton = app.buttons["btn_siriOpenShortcuts"]
        reveal(backTapButton)
        backTapButton.tap()
        let create = app.buttons["btn_backtapCreate"]
        reveal(create)
        attach("back-tap-\(language)")
        let tryNow = app.buttons["btn_backtapTry"]
        reveal(tryNow)
        tryNow.tap()
        let cancel = app.buttons["btn_cancelAddTransaction"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 6))
        attach("quick-add-\(language)")
        cancel.tap()
        app.buttons[close].firstMatch.tap()

        let bankButton = app.buttons["btn_siriBankAutomation"]
        reveal(bankButton)
        bankButton.tap()
        let openShortcuts = app.buttons["btn_bankGuideOpenShortcuts"]
        XCTAssertTrue(openShortcuts.waitForExistence(timeout: 5))
        attach("bank-guide-\(language)")
        reveal(openShortcuts)
        attach("bank-guide-action-\(language)")
    }

    @MainActor
    private func reveal(_ element: XCUIElement) {
        for _ in 0..<18 {
            if element.isHittable { return }
            app.scrollViews.firstMatch.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
    }

    @MainActor
    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "r17-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
