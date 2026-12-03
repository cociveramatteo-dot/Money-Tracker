import XCTest

/// S-86: with «Oscura importi» on, the Movements list hides every amount
/// (rows and day totals), not only the totals block and the «Da confermare» rows.
final class HideAmountsMovementsUITests: MoneyTrackerUITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT",
                               "-hideBalance", "YES"]
        app.launch()
    }

    @MainActor
    func testMovementsListHidesRowAndDayAmounts() throws {
        let name = uniqueName("Oscura")
        tapFAB(menuItem: "fabMenu_addTransaction")
        enterTransactionField("tf_amount", text: "37,41")
        enterTransactionField("tf_name", text: name)
        saveTransactionForm()

        goToTab("Movimenti")
        openTransactionsSection("Tutti")
        clearTransactionFilters()
        XCTAssertTrue(scrollToTransactionRow(named: name).waitForExistence(timeout: 5), "Movimento \(name) non trovato")

        let visibleAmount = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "37,41"))
        XCTAssertEqual(visibleAmount.count, 0, "Importo visibile con Oscura importi attivo")
        let masked = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "••••"))
        XCTAssertGreaterThan(masked.count, 0, "Nessun importo oscurato nella lista")
    }
}
