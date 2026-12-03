import XCTest

/// Captures the four requested presentation variants without changing existing tests.
final class SentieroStatisticsUITests: MoneyTrackerUITestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor private func capture(language: String, size: String, bottomSwipes: Int = 1, dark: Bool = false) {
        let previous = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = previous }
        XCUIDevice.shared.appearance = dark ? .dark : .light
        app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-AppleLanguages", "(\(language))", "-AppleLocale", language,
                               "-UIPreferredContentSizeCategoryName", size]
        app.launch()
        goToTab("Statistiche")
        XCTAssertTrue(app.buttons["statistics_pdf"].waitForExistence(timeout: 5))
        save("S6-\(language)-\(size)-top")
        let yearRange = app.buttons["statistics_range_12"]
        XCTAssertEqual(yearRange.label, language == "de" ? "12 Mon." : "12 mesi")
        yearRange.tap()
        XCTAssertTrue(yearRange.isSelected)
        save("S6-\(language)-\(size)-12M")
        app.buttons["statistics_range_6"].tap()
        for _ in 0..<bottomSwipes { app.swipeUp() }
        save("S6-\(language)-\(size)-bottom")
        app.terminate()
    }
    @MainActor private func save(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    @MainActor func testItalian() { capture(language: "it", size: "UICTContentSizeCategoryL") }
    @MainActor func testXL() { capture(language: "it", size: "UICTContentSizeCategoryXL") }
    @MainActor func testGerman() { capture(language: "de", size: "UICTContentSizeCategoryL") }
    @MainActor func testGermanAXXL() { capture(language: "de", size: "UICTContentSizeCategoryAccessibilityXL", bottomSwipes: 2) }
    @MainActor func testDark() { capture(language: "it", size: "UICTContentSizeCategoryL", dark: true) }
}
