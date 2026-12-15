import XCTest

/// Catture per il sito (iPhone sticky e schede): una per schermata, chiaro, italiano, dati demo.
/// Non è un test di regressione: serve a rifare le immagini di `SOCIAL/landing/assets` dalla build di oggi.
/// Prima: `xcrun simctl status_bar <sim> override --time 9:41 --cellularBars 4 --batteryLevel 100 --batteryState charged`.
/// Il badge «MODALITÀ DEMO» si toglie dopo, in post-produzione (vedi SOCIAL/caroselli/v2/lib.py).
class SiteScreenshotsUITests: XCTestCase {
    /// Lingua delle catture: la sottoclasse inglese rifà le immagini di `en.html`.
    class var language: String { "it" }
    class var locale: String { "it_IT" }
    class var prefix: String { "site__" }
    class var amountText: String { "18,50" }
    class var nameText: String { "Esselunga" }
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-AppleLanguages", "(\(Self.language))", "-AppleLocale", Self.locale,
                               "-AppleInterfaceStyle", "Light", "-S91ResetWelcome", "-S91ResetTips", "-HideDemoBanner"]
        app.launch()
        XCTAssertTrue(app.buttons["tab_home"].waitForExistence(timeout: 30))
        for label in ["Salta", "Non ora", "Chiudi", "Più tardi", "Skip", "Not now", "Close", "Later"] where app.buttons[label].exists { app.buttons[label].tap() }
    }

    private func shot(_ name: String) {
        sleep(1)
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = "\(Self.prefix)\(name)"; a.lifetime = .keepAlways; add(a)
    }

    private func tab(_ id: String) {
        let b = app.buttons[id]
        if b.waitForExistence(timeout: 5) { b.tap() }
    }

    private func scrollUntil(_ element: XCUIElement, max: Int = 14) {
        for _ in 0..<max where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
    }

    /// Le due immagini della sezione «Novità»: nuvoletta del sentiero e pannello scorciatoie.
    func testCaptureSentieroAndPanel() throws {
        tab("tab_home"); sleep(2)
        // Primo punto rosso del sentiero (dati demo): la nuvoletta resta 4 secondi.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.343)).tap()
        shot("sentiero")
        sleep(5)
        app.buttons["tab_home"].press(forDuration: 1.4)
        shot("pannello")
    }

    /// Anteprima dell'importazione: usa l'harness DEBUG (archivio in memoria vuoto, backup demo).
    func testCaptureImportPreview() throws {
        app.terminate()
        app.launchArguments += ["-ImportUITestHarness"]
        app.launch()
        let gear = app.buttons.matching(NSPredicate(format: "label IN %@", ["Impostazioni", "Settings"])).firstMatch
        XCTAssertTrue(gear.waitForExistence(timeout: 30))
        gear.tap()
        let row = app.buttons["settings_importData"]
        scrollUntil(row)
        row.tap()
        let demo = app.buttons["Backup demo"]
        XCTAssertTrue(demo.waitForExistence(timeout: 5))
        demo.tap()
        XCTAssertTrue(app.buttons["import_apply"].waitForExistence(timeout: 15))
        shot("importa")
    }

    func testCaptureSiteScreens() throws {
        tab("tab_home"); shot("home")
        tab("tab_movimenti"); shot("movimenti")
        tab("tab_statistiche"); shot("statistiche")
        tab("tab_pianifica"); shot("pianifica")
        tab("tab_conti"); shot("conti")

        // Aggiungi: modulo compilato (categoria automatica).
        tab("tab_home")
        if app.buttons["fabButton"].waitForExistence(timeout: 5) {
            app.buttons["fabButton"].tap()
            let add = app.buttons["fabMenu_addTransaction"]
            if add.waitForExistence(timeout: 3) {
                add.tap()
                let amount = app.textFields["tf_amount"]
                if amount.waitForExistence(timeout: 5) { amount.tap(); amount.typeText(Self.amountText) }
                let name = app.textFields["tf_name"]
                if name.waitForExistence(timeout: 3) { name.tap(); name.typeText(Self.nameText) }
                // Chiude la tastiera senza salvare (il tasto «Fine» salverebbe): trascinamento lento verso il basso sul modulo.
                if app.keyboards.count > 0 {
                    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.50))
                        .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.80)))
                    sleep(1)
                }
                XCTAssertEqual(app.keyboards.count, 0, "La tastiera deve chiudersi trascinando il modulo")
                shot("aggiungi")
                for c in ["Annulla", "Cancel"] where app.buttons[c].exists { app.buttons[c].tap() }
            }
        }

        // Ricorrenze: pagina delle serie dai filtri di Movimenti.
        tab("tab_movimenti")
        let chips = app.scrollViews["tx_typeChips"]
        if chips.waitForExistence(timeout: 5) {
            chips.swipeRight()
            let rec = app.buttons["txFilterBlock_Ricorrenti"]
            for _ in 0..<5 where !(rec.exists && chips.frame.contains(rec.frame)) { chips.swipeLeft() }
            if rec.exists { rec.tap(); shot("ricorrenze") }
        }

        // Spese divise: filtro «Da rimborsare» dalla card «Da recuperare» della Home.
        tab("tab_home")
        let toggle = app.buttons["home_openCreditsCard_toggle"]
        scrollUntil(toggle)
        if toggle.exists && (toggle.value as? String) != "Aperto" { toggle.tap() }
        let seeAll = app.buttons["home_openCredits_seeAll"]
        scrollUntil(seeAll)
        if seeAll.exists && seeAll.isHittable { seeAll.tap(); shot("spese-divise") }
        else {
            // Alternativa: il badge «Da recuperare» nella card Sentiero apre gli stessi crediti aperti.
            tab("tab_home")
            let badge = app.buttons["home_openCredits"]
            if badge.waitForExistence(timeout: 5) { badge.tap(); sleep(1); shot("spese-divise") }
        }

        // Comandi iOS e Importa: dalle Impostazioni.
        tab("tab_home")
        let gear = app.buttons.matching(NSPredicate(format: "label IN %@", ["Impostazioni", "Settings"])).firstMatch
        if gear.waitForExistence(timeout: 5) {
            gear.tap()
            let importRow = app.buttons["settings_importData"]
            scrollUntil(importRow)
            let siri = app.buttons["btn_automationSiri"]
            scrollUntil(siri)
            if siri.exists && siri.isHittable { siri.tap(); shot("comandi") }
        }
    }
}


/// Stesse catture con l'app in inglese (per `en.html`): nomi `site-en__<schermata>`.
final class SiteScreenshotsEnglishUITests: SiteScreenshotsUITests {
    override class var language: String { "en" }
    override class var locale: String { "en_US" }
    override class var prefix: String { "site-en__" }
    override class var amountText: String { "18.50" }
    override class var nameText: String { "Groceries" }
}

/// QA iPad: il tema scuro scelto dal sistema (`simctl ui … appearance dark`) deve arrivare all'app, senza argomenti di avvio.
final class IPadDarkAppearanceProbeUITests: XCTestCase {
    func testHomeFollowsSystemDark() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT", "-S91ResetWelcome", "-S91ResetTips"]
        app.launch()
        XCTAssertTrue(app.buttons["tab_home"].waitForExistence(timeout: 30))
        sleep(1)
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = "probe__home-dark-system"; a.lifetime = .keepAlways; add(a)
    }
}
