import XCTest

/// S-86: with «Oscura importi» on, Statistics and Habits hide every amount
/// like Home and Movements (tiles, category rows, habit cards).
final class HideAmountsStatisticsUITests: MoneyTrackerUITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT",
                               "-hideBalance", "YES"]
        app.launch()
    }

    /// Any Italian-formatted amount («37,41», «1.234,00 €»).
    private var visibleAmounts: XCUIElementQuery {
        app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", ".*[0-9],[0-9]{2}.*"))
    }

    private var maskedAmounts: XCUIElementQuery {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "••••"))
    }

    @MainActor
    func testStatisticsAndHabitsHideAmounts() throws {
        tapFAB(menuItem: "fabMenu_addTransaction")
        enterTransactionField("tf_amount", text: "37,41")
        enterTransactionField("tf_name", text: uniqueName("Oscura"))
        saveTransactionForm()

        goToTab("Statistiche")
        XCTAssertTrue(app.staticTexts["statistics_categories_title"].waitForExistence(timeout: 5))
        XCTAssertGreaterThan(maskedAmounts.count, 0, "Nessun importo oscurato in Statistiche")
        XCTAssertEqual(visibleAmounts.count, 0, "Importo visibile in Statistiche con Oscura importi attivo")

        let button = app.buttons["btn_openHabits"]
        for _ in 0..<4 where !button.isHittable { app.swipeUp() }
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
        XCTAssertTrue(app.navigationBars["Abitudini"].waitForExistence(timeout: 5))
        XCTAssertEqual(visibleAmounts.count, 0, "Importo visibile in Abitudini con Oscura importi attivo")
        let card = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "habitCard_")).firstMatch
        // Demo data always seeds recurring series, so a habit card must be there.
        XCTAssertTrue(card.waitForExistence(timeout: 5), "Nessuna abitudine nei dati demo")
        XCTAssertTrue(card.label.contains("••••"), "Abitudine senza importo oscurato: \(card.label)")

        // Series detail: card and history rows stay masked too.
        card.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "Storico")).firstMatch
            .waitForExistence(timeout: 5))
        XCTAssertGreaterThan(maskedAmounts.count, 0, "Nessun importo oscurato nel dettaglio abitudine")
        XCTAssertEqual(visibleAmounts.count, 0, "Importo visibile nel dettaglio abitudine con Oscura importi attivo")
    }
}
