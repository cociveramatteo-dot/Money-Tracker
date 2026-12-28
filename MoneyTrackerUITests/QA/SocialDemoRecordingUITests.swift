import XCTest

/// Percorso lento e «da persona» per la registrazione video dei social (non è un test di regressione).
/// Lo lancia SOCIAL/video/registra-app.py, che registra il simulatore e legge le righe «MARK nome epoch».
final class SocialDemoRecordingUITests: XCTestCase {
    func testRecordTour() throws {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT",
                               "-AppleInterfaceStyle", "Light", "-S91ResetWelcome", "-S91ResetTips", "-HideDemoBanner"]
        app.launch()
        XCTAssertTrue(app.buttons["tab_home"].waitForExistence(timeout: 30))
        for label in ["Salta", "Non ora", "Chiudi", "Più tardi"] where app.buttons[label].exists { app.buttons[label].tap() }
        func mark(_ name: String) { print("MARK \(name) \(Date().timeIntervalSince1970)"); fflush(stdout) }
        func drag(_ from: CGFloat, _ to: CGFloat) {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to)),
                       withVelocity: 260, thenHoldForDuration: 0.1)
        }

        // Importi nascosti con l'occhio: nel video il personaggio non ha i saldi dei dati demo.
        let eye = app.buttons.matching(NSPredicate(format: "identifier CONTAINS 'eye' OR label CONTAINS[c] 'nascondi'")).firstMatch
        if eye.waitForExistence(timeout: 5) { eye.tap() }
        sleep(2)
        mark("sentiero")
        sleep(1)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.875, dy: 0.346)).tap()
        sleep(3)
        if eye.exists { eye.tap() }

        app.buttons["tab_pianifica"].tap(); sleep(1)
        mark("budget")
        sleep(1); drag(0.75, 0.55); sleep(1); drag(0.55, 0.70); sleep(1)

        app.buttons["tab_statistiche"].tap(); sleep(1)
        drag(0.80, 0.30); sleep(1)
        mark("categorie")
        sleep(1); drag(0.70, 0.55); sleep(2)

        app.buttons["tab_movimenti"].tap(); sleep(1)
        mark("recupero")
        sleep(1)
        let chip = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'rimborsare'")).firstMatch
        if chip.waitForExistence(timeout: 5) { chip.tap() }
        sleep(4)
        mark("fine")
    }
}
