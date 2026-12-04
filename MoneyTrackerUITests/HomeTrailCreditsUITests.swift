import XCTest

final class HomeTrailCreditsUITests: XCTestCase {
    @MainActor
    func testHomeShowsCreditsWithoutThePlanningSummary() {
        checkHero(contentSize: "UICTContentSizeCategoryL")
    }

    @MainActor
    func testHomeKeepsCreditsAndForecastVisibleAtAccessibilitySize() {
        checkHero(contentSize: "UICTContentSizeCategoryAccessibilityXL")
    }

    @MainActor
    private func checkHero(contentSize: String) {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT",
                               "-UIPreferredContentSizeCategoryName", contentSize]
        app.launch()
        let credits = app.descendants(matching: .any)["home_openCredits"].firstMatch
        XCTAssertTrue(credits.waitForExistence(timeout: 12))
        XCTAssertTrue(credits.label.contains("Da recuperare"))
        XCTAssertTrue(credits.label.contains("€"))
        XCTAssertTrue(app.descendants(matching: .any)["home_expectedBalance"].firstMatch.exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "moviment")).allElementsBoundByIndex.contains {
            $0.label.localizedCaseInsensitiveContains("pianificat")
        })
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = contentSize
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
