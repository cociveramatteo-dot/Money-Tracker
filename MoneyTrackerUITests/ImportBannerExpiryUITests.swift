import XCTest

final class ImportBannerExpiryUITests: XCTestCase {
    @MainActor
    func testExpiredBannerDismissesAfterBackingOutOfUndo() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-ImportUITestHarness",
                               "-AppleLanguages", "(it)", "-AppleLocale", "it"]
        app.launch()

        let settings = app.buttons["Impostazioni"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        let importButton = app.buttons["settings_importData"]
        XCTAssertTrue(importButton.waitForExistence(timeout: 5))
        for _ in 0..<10 where !importButton.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(importButton.isHittable)
        importButton.tap()
        let backup = app.buttons["Backup demo"]
        XCTAssertTrue(backup.waitForExistence(timeout: 5))
        backup.tap()

        let apply = app.buttons["import_apply"]
        XCTAssertTrue(apply.waitForExistence(timeout: 15))
        apply.tap()

        let undo = app.buttons["import_bannerUndo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 15))
        undo.tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertFalse(alert.waitForNonExistence(timeout: 9))
        alert.buttons["Indietro"].tap()

        let banner = app.staticTexts["import_bannerText"]
        XCTAssertTrue(banner.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["settings_undoImport"].exists)
    }
}
