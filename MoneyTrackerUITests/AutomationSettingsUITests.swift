import XCTest

final class AutomationSettingsUITests: MoneyTrackerUITestCase {
    @MainActor
    func testAutomationScreensAndGuidePreviewsInItalianLight() {
        checkAutomationScreens(language: "it", settings: "Impostazioni", dark: false)
    }

    @MainActor
    func testAutomationScreensAndGuidePreviewsInGermanAccessibilityDark() {
        checkAutomationScreens(language: "de", settings: "Einstellungen", dark: true)
    }

    @MainActor
    private func checkAutomationScreens(language: String, settings: String, dark: Bool) {
        let previous = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = previous }
        XCUIDevice.shared.appearance = dark ? .dark : .light
        app = XCUIApplication()
        app.launchArguments = [
            "--uitesting", "-AppleLanguages", "(\(language))", "-AppleLocale", language,
            "-UIPreferredContentSizeCategoryName",
            dark ? "UICTContentSizeCategoryAccessibilityXL" : "UICTContentSizeCategoryL",
        ]
        app.launch()
        let settingsButton = app.buttons[settings].firstMatch
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 10))
        settingsButton.tap()

        let siri = app.buttons["btn_automationSiri"]
        reveal(siri)
        attach("automations-\(language)")
        siri.tap()
        let siriTitle = dark ? app.staticTexts["automationPageTitle"] : app.navigationBars["Automazioni Siri"]
        XCTAssertTrue(siriTitle.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(app.scrollViews.firstMatch.staticTexts.count, 3)
        app.navigationBars.firstMatch.buttons.firstMatch.tap()

        let bank = app.buttons["btn_siriBankAutomation"]
        reveal(bank)
        bank.tap()
        XCTAssertTrue(app.switches.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["btn_bankOpenInbox"].exists)
        XCTAssertTrue(app.buttons["btn_bankOpenMemory"].exists)
        let guide = app.buttons["btn_bankOpenGuide"]
        reveal(guide)
        guide.tap()
        let bankImport = app.buttons["btn_bankGuideOpenShortcuts"]
        reveal(bankImport)
        attach("automations-bank-\(language)")
        let closeGuide = app.buttons["btn_bankGuideClose"]
        closeGuide.tap()
        let guideDismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: closeGuide)
        XCTAssertEqual(XCTWaiter.wait(for: [guideDismissed], timeout: 5), .completed)
        XCTAssertTrue(guide.isHittable)
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["btn_closeSettings"].waitForExistence(timeout: 5))

        let shortcut = app.buttons["btn_siriOpenShortcuts"]
        reveal(shortcut)
        shortcut.tap()
        let preview = app.buttons["automationPreview_automation-movement"]
        reveal(preview)
        attach("automations-back-tap-\(language)")
        preview.tap()
        let close = app.buttons["btn_automationPreviewClose"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        attach("automations-preview-\(language)")
        close.tap()
        XCTAssertTrue(app.buttons["btn_backtapCreate"].exists)
        reveal(app.buttons["automationPreview_automation-back-run"], swipes: 24)
        let tryNow = app.buttons["btn_backtapTry"]
        reveal(tryNow)
        tryNow.tap()
        XCTAssertTrue(app.buttons["btn_cancelAddTransaction"].waitForExistence(timeout: 7))
    }

    @MainActor
    private func reveal(_ element: XCUIElement, swipes: Int = 16, file: StaticString = #filePath, line: UInt = #line) {
        let scroll = app.scrollViews.firstMatch
        for _ in 0..<swipes where !element.isHittable { scroll.swipeUp() }
        for _ in 0..<swipes where !element.isHittable { scroll.swipeDown() }
        XCTAssertTrue(element.isHittable, "Missing element: \(element)", file: file, line: line)
    }

    @MainActor
    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
