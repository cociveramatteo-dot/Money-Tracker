import XCTest

/// QA Fase 7 · persone: tre utenti sintetici con abitudini diverse usano l'app come farebbero davvero.
/// Non cercano di «rompere» (lo fa la scimmia): verificano che i gesti normali di chi ha fretta, poca vista o poca pazienza funzionino.
final class PersonaUITests: MoneyTrackerUITestCase {

    private func addExpense(_ name: String, amount: String) {
        tapFAB(menuItem: "fabMenu_addTransaction")
        enterTransactionField("tf_amount", text: amount)
        enterTransactionField("tf_name", text: name)
        saveTransactionForm()
    }

    /// «Giulia, studentessa»: registra tre spese di fila a fine giornata, con la virgola decimale, poi guarda tutto.
    func testStudentRegistersThreeExpensesInARow() throws {
        goToTab("Movimenti")
        openTransactionsSection("Tutti")
        clearTransactionFilters()
        let names = [uniqueName("Caffe"), uniqueName("Libro"), uniqueName("Bus")]
        for (name, amount) in zip(names, ["1,20", "23", "1,50"]) { addExpense(name, amount: amount) }
        for name in names.reversed() {   // dalla più recente: la lista si scorre solo verso il basso
            XCTAssertTrue(scrollToTransactionRow(named: name).waitForExistence(timeout: 5), "\(name) non è comparsa")
        }
        for tab in ["Statistiche", "Conti", "Pianifica", "Home"] {
            goToTab(tab)
            XCTAssertEqual(app.state, .runningForeground, "\(tab): l'app non è più in primo piano")
            XCTAssertTrue(app.buttons["tab_\(tab.lowercased())"].isSelected || app.buttons["tab_\(tab.lowercased())"].exists, "\(tab): barra delle tab assente")
        }
    }

    /// «Marco, di fretta»: inizia una spesa, ci ripensa e annulla: non deve restare niente.
    func testHurriedUserCancelsAndNothingIsSaved() throws {
        goToTab("Movimenti")
        openTransactionsSection("Tutti")
        clearTransactionFilters()
        let name = uniqueName("Annullata")
        tapFAB(menuItem: "fabMenu_addTransaction")
        enterTransactionField("tf_amount", text: "99")
        enterTransactionField("tf_name", text: name)
        let cancel = app.buttons["Annulla"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.tap()
        // Se compare una conferma di scarto, la accetta.
        for label in ["Scarta", "Elimina", "Scarta modifiche"] where app.buttons[label].waitForExistence(timeout: 0.5) { app.buttons[label].tap(); break }
        XCTAssertTrue(app.buttons["fabButton"].waitForExistence(timeout: 5))
        XCTAssertFalse(transactionRow(named: name).exists, "La spesa annullata è stata salvata")
    }
}

/// «Nonna Rosa, testo gigante e tema scuro»: stessa spesa, ma con i caratteri al massimo.
final class PersonaLargeTextUITests: XCTestCase {
    func testGrandmotherAddsExpenseAtLargestText() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-AppleInterfaceStyle", "Dark",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(app.buttons["tab_home"].waitForExistence(timeout: 30))
        let fab = app.buttons["fabButton"]
        XCTAssertTrue(fab.waitForExistence(timeout: 5)); fab.tap()
        let item = app.buttons["fabMenu_addTransaction"]
        XCTAssertTrue(item.waitForExistence(timeout: 3)); item.tap()
        let amount = app.textFields["tf_amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5), "Campo importo non raggiungibile a testo gigante")
        XCTAssertTrue(amount.isHittable)
        amount.tap(); amount.typeText("18")
        XCTAssertTrue(app.buttons["Annulla"].exists, "«Annulla» sparito a testo gigante")
    }
}
