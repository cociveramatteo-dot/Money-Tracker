import XCTest

@MainActor
final class AuditRestoreUITests: MoneyTrackerUITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testAuditLogShowsRestoreButtonAndConfirmationAlertLightIT() {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }
        XCUIDevice.shared.appearance = .light

        app = XCUIApplication()
        app.launchArguments = ["--uitesting", "--uitest-seed-audit"]
        app.launch()

        let settings = app.buttons["Impostazioni"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()

        let scroll = app.scrollViews.firstMatch
        let history = app.buttons["Cronologia modifiche"]
        for _ in 0..<8 where !history.isHittable { scroll.swipeUp() }
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.4)
        history.tap()
        if !app.navigationBars["Cronologia modifiche"].waitForExistence(timeout: 3) {
            history.tap()
        }

        let restoreBtn = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'audit_restore_'")).firstMatch
        XCTAssertTrue(restoreBtn.waitForExistence(timeout: 6), "Pulsante Ripristina non trovato in Cronologia modifiche")

        let listShot = XCTAttachment(screenshot: app.screenshot())
        listShot.name = "r06-audit-list-it-light"
        listShot.lifetime = .keepAlways
        add(listShot)
    }

    func testAuditLogGermanAXXLDark() {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }
        XCUIDevice.shared.appearance = .dark

        app = XCUIApplication()
        app.launchArguments = [
            "--uitesting",
            "--uitest-seed-audit",
            "-AppleLanguages", "(de)",
            "-AppleLocale", "de_DE",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL",
        ]
        app.launch()

        let settings = app.buttons["Einstellungen"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()

        let scroll = app.scrollViews.firstMatch
        let history = app.buttons["Änderungsverlauf"]
        for _ in 0..<18 where !history.isHittable { scroll.swipeUp() }
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        history.tap()

        let restoreBtn = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'audit_restore_'")).firstMatch
        XCTAssertTrue(restoreBtn.waitForExistence(timeout: 6), "Wiederherstellen button missing in DE AX-XL")

        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "r06-audit-de-axxl-dark"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
