import XCTest

final class OverdueEndOfMonthUITests: MoneyTrackerUITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testMonthEndAndNextMonthItalianLight() {
        checkOptions(language: "it", locale: "it_IT", settings: "Impostazioni",
                     monthEnd: "A fine mese", nextMonth: "Il mese dopo", darkXL: false)
    }

    @MainActor
    func testMonthEndAndNextMonthGermanDarkXL() {
        checkOptions(language: "de", locale: "de_DE", settings: "Einstellungen",
                     monthEnd: "Am Monatsende", nextMonth: "Im nächsten Monat", darkXL: true)
    }

    @MainActor
    private func checkOptions(language: String, locale: String, settings: String, monthEnd: String, nextMonth: String, darkXL: Bool) {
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

        let gear = app.buttons[settings].firstMatch
        XCTAssertTrue(gear.waitForExistence(timeout: 8))
        gear.tap()
        let picker = app.descendants(matching: .any).matching(identifier: "settings_overdueDelay").firstMatch
        reveal(picker)
        picker.tap()
        let monthEndOption = app.buttons[monthEnd].firstMatch
        XCTAssertTrue(monthEndOption.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons[nextMonth].firstMatch.exists)
        attach("menu-\(language)")
        monthEndOption.tap()
        XCTAssertTrue(picker.label.contains(monthEnd))
        attach("selected-\(language)")

        app.buttons["btn_closeSettings"].tap()
        gear.tap()
        reveal(picker)
        XCTAssertTrue(picker.label.contains(monthEnd))
    }

    @MainActor
    private func reveal(_ element: XCUIElement) {
        for _ in 0..<12 {
            if element.isHittable { return }
            app.scrollViews.firstMatch.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
    }

    @MainActor
    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "r18-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
