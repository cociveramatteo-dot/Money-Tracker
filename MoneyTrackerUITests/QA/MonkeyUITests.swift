import XCTest

/// QA Fase 6 · «scimmia»: tocchi, scorrimenti e pressioni lunghe casuali (seme fisso → riproducibile).
/// Dopo ogni gruppo di azioni l'app deve essere ancora in primo piano. Se esce (crash) il test fallisce con il seme e
/// il numero d'azione, così il percorso si rifà identico. Gira sui dati demo (nessun dato vero, nessuna rete).
final class MonkeyUITests: XCTestCase {
    struct Rng { var s: UInt64
        mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
        mutating func unit() -> Double { Double(next() % 10_000) / 10_000 }
        mutating func int(_ n: Int) -> Int { Int(next() % UInt64(max(n, 1))) }
    }

    override func setUpWithError() throws { continueAfterFailure = false; executionTimeAllowance = 1500 }

    private func runMonkey(seed: UInt64, actions: Int, extraArgs: [String] = []) {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"] + extraArgs
        app.launch()
        XCTAssertTrue(app.buttons["tab_home"].waitForExistence(timeout: 30))
        var rng = Rng(s: seed)
        var relaunches = 0
        for step in 0..<actions {
            if app.state != .runningForeground {
                // Un tocco può aver aperto un'altra app (Impostazioni di sistema, Mail…): non è un crash dell'app.
                app.activate()
                if app.state != .runningForeground { XCTFail("L'app non è più in primo piano (seed \(seed), azione \(step))"); return }
                relaunches += 1
            }
            let window = app.windows.firstMatch
            let point = window.coordinate(withNormalizedOffset: CGVector(dx: 0.05 + rng.unit() * 0.9, dy: 0.06 + rng.unit() * 0.86))
            switch rng.int(10) {
            case 0...5: point.tap()
            case 6: point.press(forDuration: 0.6)
            case 7: app.swipeUp(velocity: .fast)
            case 8: app.swipeDown(velocity: .fast)
            default: point.doubleTap()
            }
            // Ogni tanto chiude schede/alert e torna alla Home, per non restare intrappolata in una sola schermata.
            if step % 25 == 24 {
                for label in ["Annulla", "Chiudi", "Fatto", "Salta", "Non ora", "OK"] { let b = app.buttons[label].firstMatch; if b.exists && b.isHittable { b.tap() } }
                let home = app.buttons["tab_home"]; if home.exists && home.isHittable { home.tap() }
            }
        }
        XCTAssertEqual(app.state, .runningForeground, "L'app non è in primo piano a fine scimmia (seed \(seed))")
        print("QA-MONKEY seed=\(seed) azioni=\(actions) uscite-dall'app=\(relaunches)")
    }

    func testMonkeyDemoData() { runMonkey(seed: 20261210, actions: 450) }
    func testMonkeyDemoDataSecondSeed() { runMonkey(seed: 7, actions: 450) }
    func testMonkeyBigTextDarkGerman() {
        runMonkey(seed: 99, actions: 350, extraArgs: ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-AppleInterfaceStyle", "Dark", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
    }
}
