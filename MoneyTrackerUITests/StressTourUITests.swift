import XCTest

/// Giro visivo dello stress test (2026-12-10): ogni scheda in chiaro, scuro e tedesco con testo grande.
/// Gli screenshot vanno in /tmp/stress-shots (solo per l'ispezione; il test verifica che nulla si rompa).
final class StressTourUITests: XCTestCase {
    private func shot(_ app: XCUIApplication, _ name: String) {
        let dir = URL(fileURLWithPath: "/tmp/stress-shots")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
    }

    func testVisualTour() throws {
        let configs: [(String, [String])] = [
            ("light-it", ["-AppleLanguages", "(it)", "-AppleLocale", "it_IT"]),
            ("dark-it", ["-AppleLanguages", "(it)", "-AppleLocale", "it_IT", "-AppleInterfaceStyle", "Dark"]),
            ("dark-de-xxl", ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-AppleInterfaceStyle", "Dark",
                             "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]),
        ]
        for (name, extra) in configs {
            let app = XCUIApplication()
            app.launchArguments = ["--uitesting", "-S91ResetTour"] + extra
            app.launch()
            for tab in ["home", "movimenti", "statistiche", "pianifica", "conti"] {
                let button = app.buttons["tab_\(tab)"]
                XCTAssertTrue(button.waitForExistence(timeout: 10), "\(name): tab \(tab) assente")
                button.tap()
                sleep(2)
                shot(app, "\(name)-\(tab)")
            }
            // FAB → Nuovo movimento, poi Impostazioni
            app.buttons["tab_home"].tap()
            if app.buttons["fabButton"].waitForExistence(timeout: 5) {
                app.buttons["fabButton"].tap()
                sleep(1)
                shot(app, "\(name)-fab-menu")
                if app.buttons["fabMenu_addTransaction"].waitForExistence(timeout: 3) {
                    app.buttons["fabMenu_addTransaction"].tap()
                    sleep(2)
                    shot(app, "\(name)-nuovo-movimento")
                    app.swipeDown(velocity: .fast)
                    sleep(1)
                }
            }
            app.buttons["tab_movimenti"].tap()
            if app.buttons["btn_openSettings"].waitForExistence(timeout: 5) {
                app.buttons["btn_openSettings"].tap()
                sleep(2)
                shot(app, "\(name)-impostazioni-0")
                for page in 1...4 {
                    app.swipeUp(); sleep(1)
                    shot(app, "\(name)-impostazioni-\(page)")
                }
            }
            app.terminate()
        }
    }
}
