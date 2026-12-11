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

    // Un test per combinazione: su iPad il rilancio dell'app nello stesso test falliva («Failed to terminate»).
    func testMatrixChiaroXS() throws { try run(Self.combos[0]) }
    func testMatrixChiaroBase() throws { try run(Self.combos[1]) }
    func testMatrixScuroBase() throws { try run(Self.combos[2]) }
    func testMatrixChiaroAX5() throws { try run(Self.combos[3]) }
    func testMatrixScuroAX3() throws { try run(Self.combos[4]) }

    private func run(_ combo: Combo) throws {
        do {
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
        }
    }
}

/// QA-008: a testo gigante le intestazioni non devono sovrapporsi né spezzare «PDF» lettera per lettera.
/// (Il titolo «Nuovo movimento» a testo normale, QA-007, si verifica a vista nella matrice: un testo troncato espone comunque l'etichetta intera.)
final class HeaderLayoutUITests: XCTestCase {
    private func launch(size: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT",
                                "-UIPreferredContentSizeCategoryName", size, "-S91ResetWelcome", "-S91ResetTips"]
        app.launch()
        return app
    }

    func testStatisticsHeaderAtMaxAccessibilitySize() throws {
        let app = launch(size: "UICTContentSizeCategoryAccessibilityXXXL")
        XCTAssertTrue(app.buttons["tab_statistiche"].waitForExistence(timeout: 30))
        app.buttons["tab_statistiche"].tap()
        let pdf = app.buttons["statistics_pdf"]
        XCTAssertTrue(pdf.waitForExistence(timeout: 5))
        // «PDF» su una riga: il pulsante è più largo che alto. Spezzato lettera per lettera sarebbe alto e stretto.
        XCTAssertGreaterThan(pdf.frame.width, pdf.frame.height, "il pulsante PDF è andato a capo")
        XCTAssertLessThanOrEqual(pdf.frame.maxX, app.windows.firstMatch.frame.maxX + 1, "PDF fuori dallo schermo")
    }

    func testIconButtonsStayInsideScreenAtMaxAccessibilitySize() throws {
        let app = launch(size: "UICTContentSizeCategoryAccessibilityXXXL")
        XCTAssertTrue(app.buttons["tab_pianifica"].waitForExistence(timeout: 30))
        for tab in ["tab_pianifica", "tab_conti"] {
            app.buttons[tab].tap()
            let screen = app.windows.firstMatch.frame
            let settings = app.buttons["Impostazioni"].firstMatch
            XCTAssertTrue(settings.waitForExistence(timeout: 5), "\(tab): Impostazioni assente")
            XCTAssertGreaterThanOrEqual(settings.frame.minX, screen.minX, "\(tab): icona fuori a sinistra")
            XCTAssertLessThanOrEqual(settings.frame.maxX, screen.maxX + 1, "\(tab): icona fuori a destra")
            XCTAssertLessThanOrEqual(settings.frame.width, 60, "\(tab): icona ingrandita oltre il riquadro")
        }
    }
}
