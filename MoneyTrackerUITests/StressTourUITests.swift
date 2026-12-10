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
            app.terminate()
        }
    }
}
