import XCTest

final class MemorySettingsUITests: XCTestCase {
    @MainActor
    func testMemoryManagementInLightAndDark() throws {
        throw XCTSkip("ARCHIVIATO S-93a (2026-12-09): pannello «Cosa ha imparato Bucktrail» rimosso dalla UI per il lancio 1.0 (BankFeatureFlags.memoryPanelEnabled = false)")
        continueAfterFailure = false
        let appearance = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = appearance }
        for dark in [false, true] {
            XCUIDevice.shared.appearance = dark ? .dark : .light
            exerciseMemory(theme: dark ? "dark" : "light")
        }
    }

    @MainActor
    private func exerciseMemory(theme: String) {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting", "--uitesting-memory-panel", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"]
        app.launch()
        defer { app.terminate() }
        let settings = app.buttons["Impostazioni"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 12))
        settings.tap()
        let settingsScroll = app.scrollViews.firstMatch
        let open = app.buttons["memory_open"]
        reveal(open, in: settingsScroll)
        open.tap()

        let scroll = app.scrollViews["memory_scroll"]
        XCTAssertTrue(app.staticTexts["memory_title"].waitForExistence(timeout: 10))
        let all = app.buttons["memory_filter_all"]
        let first = scroll.buttons.matching(identifier: "memory_delete").firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 8))
        let initialCount = all.label
        capture(app, "01-memoria-elenco-\(theme)")

        first.tap()
        app.buttons["memory_cancel"].tap()
        XCTAssertEqual(all.label, initialCount)
        first.tap()
        app.buttons["memory_confirm"].tap()
        let undo = app.buttons["memory_undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        XCTAssertNotEqual(all.label, initialCount)
        let restore = scroll.buttons.matching(identifier: "memory_restore").firstMatch
        reveal(restore, in: scroll)
        capture(app, "02-memoria-sezioni-ripristina-\(theme)")
        restore.tap()
        XCTAssertTrue(restore.waitForNonExistence(timeout: 5))
        for _ in 0..<8 where !all.isHittable { scroll.swipeDown() }
        XCTAssertEqual(all.label, initialCount)

        let forget = scroll.buttons["memory_forget"]
        reveal(forget, in: scroll)
        forget.tap()
        let cancel = app.buttons["memory_cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        capture(app, "03-memoria-dimentica-tutto-\(theme)")
        cancel.tap()
        XCTAssertTrue(forget.waitForExistence(timeout: 5))
        forget.tap()
        app.buttons["memory_confirm"].tap()
        XCTAssertTrue(app.staticTexts["memory_empty"].waitForExistence(timeout: 8))
        XCTAssertEqual(scroll.buttons.matching(identifier: "memory_delete").count, 0)
        XCTAssertEqual(scroll.buttons.matching(identifier: "memory_restore").count, 0)
    }

    @MainActor
    private func reveal(_ element: XCUIElement, in scroll: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<18 where !element.isHittable {
            scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.79))
                .press(forDuration: 0.05, thenDragTo: scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.34)))
        }
        XCTAssertTrue(element.isHittable, "Elemento non visibile: \(element)", file: file, line: line)
    }

    @MainActor
    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
