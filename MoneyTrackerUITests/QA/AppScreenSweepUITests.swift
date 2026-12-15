import XCTest

/// Archivio «screen app 100%»: percorre ogni schermata dell'app (schede, moduli, impostazioni e le loro pagine)
/// con i dati demo e allega una cattura per ciascuna. Non è un test di regressione: serve a rifare
/// la cartella `SOCIAL/screen-app-100/` dalla build di oggi (script: `.cantiere/strumenti/screen-app-100.sh`).
/// Prima: `xcrun simctl status_bar <sim> override --time 9:41 --cellularBars 4 --batteryLevel 100 --batteryState charged`.
class AppScreenSweepUITests: XCTestCase {
    class var language: String { "it" }
    class var locale: String { "it_IT" }
    class var style: String { "Light" }
    class var prefix: String { "sweep-it-chiaro__" }
    class var crawlLimit: Int { 12 }
    private var app: XCUIApplication!
    private var counter = 0
    /// Parole che non si toccano mai nel giro (uscite, cancellazioni, ripristini, apertura di altre app).
    private let deny = ["esci", "logout", "log out", "sign out", "elimina", "cancella", "delete", "reset", "azzera", "ripristina",
                        "svuota", "rimuovi", "eye", "gearshape", "btn_openSettings", "monthpicker", "txfilterblock_tutti", "gestisci", "cerca nel", "aiuto", "guida", "feedback", "supporto", "privacy", "termini", "apple", "google"]

    override func setUpWithError() throws {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-AppleLanguages", "(\(Self.language))", "-AppleLocale", Self.locale,
                               "-AppleInterfaceStyle", Self.style, "-S91ResetWelcome", "-S91ResetTips", "-HideDemoBanner"]
        app.launch()
        XCTAssertTrue(app.buttons["tab_home"].waitForExistence(timeout: 30))
        for label in ["Salta", "Non ora", "Chiudi", "Più tardi", "Skip", "Not now", "Close", "Later"] where app.buttons[label].exists { app.buttons[label].tap() }
    }

    private func shot(_ name: String) {
        sleep(1)
        counter += 1
        let clean = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: " ", with: "-")
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = "\(Self.prefix)\(String(format: "%03d", counter))-\(clean)"; a.lifetime = .keepAlways; add(a)
    }

    private func tab(_ id: String) {
        let b = app.buttons[id]
        if b.waitForExistence(timeout: 5) { b.tap(); sleep(1) }
    }

    /// Torna a una schermata con la barra delle schede: chiude fogli, pagine e tastiera.
    /// Riavvia l'app (stato pulito: niente menu aperti, importi visibili) e torna alla scheda.
    private func relaunch(tab id: String) {
        app.terminate(); app.launch()
        _ = app.buttons["tab_home"].waitForExistence(timeout: 30)
        for label in ["Salta", "Non ora", "Chiudi", "Più tardi", "Skip", "Not now", "Close", "Later"] where app.buttons[label].exists { app.buttons[label].tap() }
        tab(id)
    }

    private func recover() {
        for _ in 0..<4 where !app.buttons["tab_home"].isHittable {
            for label in ["Annulla", "Chiudi", "Fine", "Indietro", "Cancel", "Close", "Done", "Back"] {
                let b = app.buttons[label]
                if b.exists && b.isHittable { b.tap(); sleep(1); break }
            }
            if !app.buttons["tab_home"].isHittable { app.swipeDown(velocity: .fast); sleep(1) }
        }
    }

    /// Scorre una schermata dall'alto in basso catturando ogni «pagina» (massimo `pages`).
    private func scrollShots(_ name: String, pages: Int = 4) {
        shot("\(name)-1")
        var last = app.screenshot().pngRepresentation
        for index in 2...max(2, pages) {
            app.swipeUp(velocity: .slow); sleep(1)
            let now = app.screenshot().pngRepresentation
            if now == last { break }
            last = now
            shot("\(name)-\(index)")
        }
        for _ in 0..<pages + 2 { app.swipeDown(velocity: .fast) }
    }

    /// Tocca ad uno ad uno i pulsanti visibili della schermata (fuori da barra, elenco vietato) e cattura la pagina aperta.
    private func crawl(_ name: String, tabID: String, limit: Int = 14) {
        var seen = Set<String>()
        var taken = 0
        let tabIDs: Set<String> = ["tab_home", "tab_movimenti", "tab_statistiche", "tab_pianifica", "tab_conti", "fabButton"]
        sleep(2)
        let candidates = app.buttons.allElementsBoundByIndex.prefix(80)
        var targets: [(id: String, label: String)] = []
        for b in candidates where b.exists && !b.frame.isEmpty && b.frame.intersects(app.frame) {
            let id = b.identifier, label = b.label
            let key = id.isEmpty ? label : id
            if key.isEmpty || tabIDs.contains(id) || seen.contains(key) { continue }
            let low = (label + " " + id).lowercased()
            if deny.contains(where: { low.contains($0) }) { continue }
            seen.insert(key)
            targets.append((id, label))
        }
        for target in targets.prefix(limit) {
            let element = (!target.id.isEmpty ? app.buttons[target.id] : app.buttons[target.label]).firstMatch
            guard element.exists, !element.frame.isEmpty else { continue }
            let before = app.screenshot().pngRepresentation
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); sleep(1)
            if app.screenshot().pngRepresentation == before { continue }
            let slug = (target.id.isEmpty ? target.label : target.id).prefix(40)
            shot("\(name)__\(slug)")
            taken += 1
            relaunch(tab: tabID)
        }
    }

    func testSweepAllScreens() throws {
        // 1. Le cinque schede, con scorrimento.
        tab("tab_home"); scrollShots("home", pages: 5)
        tab("tab_movimenti"); scrollShots("movimenti", pages: 4)
        tab("tab_statistiche"); scrollShots("statistiche", pages: 5)
        tab("tab_pianifica"); scrollShots("pianifica", pages: 5)
        tab("tab_conti"); scrollShots("conti", pages: 4)

        // 2. Sentiero con nuvoletta e pannello scorciatoie.
        tab("tab_home")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.343)).tap(); shot("home-sentiero-nuvoletta")
        sleep(5)
        app.buttons["tab_home"].press(forDuration: 1.4); shot("home-pannello-scorciatoie")
        recover(); tab("tab_home")

        // 3. Pulsante +, moduli di inserimento.
        if app.buttons["fabButton"].waitForExistence(timeout: 5) {
            app.buttons["fabButton"].tap(); shot("fab-menu")
            let ids = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'fabMenu_'")).allElementsBoundByIndex.map { $0.identifier }
            for id in ids {
                if !app.buttons[id].exists { app.buttons["fabButton"].tap(); sleep(1) }
                guard app.buttons[id].exists else { continue }
                app.buttons[id].tap(); shot("modulo__\(id)")
                recover(); tab("tab_home")
            }
        }

        // 4. Impostazioni e ogni sua pagina.
        tab("tab_home")
        let gear = app.buttons.matching(NSPredicate(format: "label IN %@", ["Impostazioni", "Settings"])).firstMatch
        if gear.waitForExistence(timeout: 5) {
            gear.tap(); sleep(1)
            scrollShots("impostazioni", pages: 8)
            recover()
        }

        // 5. Ogni scheda: pagine che si aprono dai suoi pulsanti.
        for (id, name) in [("tab_home", "home"), ("tab_movimenti", "movimenti"), ("tab_statistiche", "statistiche"),
                           ("tab_pianifica", "pianifica"), ("tab_conti", "conti")] {
            tab(id); crawl(name, tabID: id, limit: Self.crawlLimit)
            recover()
        }
    }
}

/// Stesso giro con tema scuro (italiano).
final class AppScreenSweepDarkUITests: AppScreenSweepUITests {
    override class var style: String { "Dark" }
    override class var prefix: String { "sweep-it-scuro__" }
    override class var crawlLimit: Int { 6 }
}

/// Stesso giro in inglese, tema chiaro.
final class AppScreenSweepEnglishUITests: AppScreenSweepUITests {
    override class var language: String { "en" }
    override class var locale: String { "en_US" }
    override class var prefix: String { "sweep-en-chiaro__" }
    override class var crawlLimit: Int { 6 }
}
