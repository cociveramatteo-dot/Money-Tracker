import XCTest

@MainActor
final class HomeCompactSplitUITests: MoneyTrackerUITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testHomeRecentMovementsCompactSplitRowLightAndDark() {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }

        for (mode, appearance) in [("light", XCUIDevice.Appearance.light), ("dark", XCUIDevice.Appearance.dark)] {
            XCUIDevice.shared.appearance = appearance
            app = XCUIApplication()
            app.launchArguments = ["--uitesting"]
            app.launch()

            // Crea una spesa divisa oggi così appare subito in «Ultimi movimenti» accanto alle righe normali
            tapFAB(menuItem: "fabMenu_addTransaction")
            enterTransactionField("tf_amount", text: "60")
            enterTransactionField("tf_name", text: "Cena R07")

            let splitBtn = app.buttons["split_type_split"]
            XCTAssertTrue(splitBtn.waitForExistence(timeout: 6), "Pulsante spesa divisa non trovato")
            splitBtn.tap()
            for idx in 0..<2 {
                let pf = app.textFields["tf_split_person_\(idx)"]
                for _ in 0..<6 where !pf.isHittable { app.swipeUp() }
                if pf.exists {
                    pf.tap()
                    pf.typeText(idx == 0 ? "Luca" : "Sara")
                    pf.typeText("\n")
                }
            }

            saveTransactionForm()

            let recentHeader = app.staticTexts["Ultimi movimenti"]
            for _ in 0..<8 where !recentHeader.isHittable { app.swipeUp() }
            XCTAssertTrue(recentHeader.waitForExistence(timeout: 6), "Sezione Ultimi movimenti non trovata")
            app.swipeUp()

            let splitRow = transactionRow(named: "Cena R07")
            XCTAssertTrue(splitRow.waitForExistence(timeout: 6), "Spesa divisa Cena R07 non visibile in Ultimi movimenti")

            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "r07-home-recent-\(mode)"
            shot.lifetime = .keepAlways
            add(shot)
        }
    }

    func testHomeRecentMovementsCompactSplitRowGermanAXXL() {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }
        XCUIDevice.shared.appearance = .light

        app = XCUIApplication()
        app.launchArguments = [
            "--uitesting",
            "-AppleLanguages", "(de)",
            "-AppleLocale", "de_DE",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL",
        ]
        app.launch()

        let header = app.staticTexts["Letzte Bewegungen"]
        for _ in 0..<14 where !header.isHittable { app.swipeUp() }
        XCTAssertTrue(header.waitForExistence(timeout: 6), "Letzte Bewegungen non trovata in DE AX-XL")
        app.swipeUp()

        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "r07-home-recent-de-axxl"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
