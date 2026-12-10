import XCTest

/// QA Fase 4 · matrice di schermate: ogni schermata principale in chiaro/scuro e con testo piccolo, normale e gigante.
/// Gli screenshot sono allegati con nome `schermata__tema__testo` ed esportati dall'xcresult (vedi QA/STATO.md).
final class ScreenshotMatrixUITests: XCTestCase {
    struct Combo { let name: String; let style: String; let size: String }
    static let combos = [
        Combo(name: "chiaro-XS", style: "Light", size: "UICTContentSizeCategoryXS"),
        Combo(name: "chiaro-base", style: "Light", size: "UICTContentSizeCategoryL"),
        Combo(name: "scuro-base", style: "Dark", size: "UICTContentSizeCategoryL"),
        Combo(name: "chiaro-AX5", style: "Light", size: "UICTContentSizeCategoryAccessibilityXXXL"),
        Combo(name: "scuro-AX3", style: "Dark", size: "UICTContentSizeCategoryAccessibilityL"),
    ]

    override func setUpWithError() throws { continueAfterFailure = true }

    private func shot(_ app: XCUIApplication, _ screen: String, _ combo: Combo) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "\(screen)__\(combo.name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testMatrix() throws {
        for combo in Self.combos {
            let app = XCUIApplication()
            app.launchArguments = ["--uitesting", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT",
                                   "-AppleInterfaceStyle", combo.style,
                                   "-UIPreferredContentSizeCategoryName", combo.size,
                                   "-S91ResetWelcome", "-S91ResetTips"]
            app.launch()
            XCTAssertTrue(app.buttons["tab_home"].waitForExistence(timeout: 30), "Home assente (\(combo.name))")
            // Dismiss di un eventuale benvenuto della guida
            for label in ["Salta", "Non ora", "Chiudi", "Più tardi"] where app.buttons[label].exists { app.buttons[label].tap() }
            sleep(1)
            shot(app, "01-home", combo)
            for (index, tab) in ["tab_movimenti", "tab_statistiche", "tab_pianifica", "tab_conti"].enumerated() {
                let button = app.buttons[tab]
                if button.waitForExistence(timeout: 5) { button.tap(); sleep(1) }
                shot(app, "0\(index + 2)-\(tab.dropFirst(4))", combo)
            }
            app.buttons["tab_home"].tap(); sleep(1)
            if app.buttons["btn_openSettings"].waitForExistence(timeout: 3) {
                app.buttons["btn_openSettings"].tap(); sleep(1)
                shot(app, "06-impostazioni", combo)
                app.swipeDown(); sleep(1)
            }
            if app.buttons["fabButton"].waitForExistence(timeout: 3) {
                app.buttons["fabButton"].tap(); sleep(1)
                shot(app, "07-fab-menu", combo)
                let first = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'fabMenu_'")).firstMatch
                if first.waitForExistence(timeout: 2) { first.tap(); sleep(1); shot(app, "08-nuovo-movimento", combo) }
            }
            app.terminate()
        }
    }
}
