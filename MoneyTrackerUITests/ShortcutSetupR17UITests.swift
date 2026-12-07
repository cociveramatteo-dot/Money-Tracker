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
            darkXL ? "UICTContentSizeCategoryAccessibilityXL" : "UICTContentSizeCategoryL",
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
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 6))
        let back = app.navigationBars.buttons[settings].firstMatch
        if back.waitForExistence(timeout: 4) {
            back.tap()
        } else {
            let closeBtn = app.buttons[close].firstMatch
            if closeBtn.exists { closeBtn.tap() } else { navigateBack() }
        }

        let bankButton = app.buttons["btn_siriBankAutomation"].firstMatch
        reveal(bankButton)
        bankButton.tap()
        let openGuide = app.buttons["btn_bankOpenGuide"].firstMatch
        XCTAssertTrue(openGuide.waitForExistence(timeout: 6))
        reveal(openGuide)
        openGuide.tap()
        let openShortcuts = app.buttons["btn_bankGuideOpenShortcuts"].firstMatch
        XCTAssertTrue(openShortcuts.waitForExistence(timeout: 6))
        attach("bank-guide-\(language)")
        reveal(openShortcuts)
        attach("bank-guide-action-\(language)")
    }

    @MainActor
    private func reveal(_ element: XCUIElement) {
        let scroll = app.scrollViews.firstMatch
        for _ in 0..<18 {
            if element.isHittable { return }
            if element.exists && element.frame.minY < 140 {
                scroll.swipeDown()
            } else {
                scroll.swipeUp()
            }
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
