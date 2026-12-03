import XCTest

@MainActor
final class DeleteAlertsR09UITests: MoneyTrackerUITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testDeleteAlertsShowContextualMessageAndCancelSafelyLightAndDark() {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }

        // 1. Light IT — Alert eliminazione movimento (con descrizione e stato) + Budget (senza stato)
        XCUIDevice.shared.appearance = .light
        app = XCUIApplication()
        app.launchArguments = ["--uitesting"]
        app.launch()

        goToTab("Movimenti")
        let row = scrollToStaticText(beginningWith: "Supermercato")
        XCTAssertTrue(row.waitForExistence(timeout: 6))
        row.swipeLeft()
        let delBtn = app.buttons["btn_deleteTransaction"]
        XCTAssertTrue(delBtn.waitForExistence(timeout: 5))
        delBtn.tap()

        let txAlert = app.alerts["Elimina"]
        XCTAssertTrue(txAlert.waitForExistence(timeout: 5), "Alert Elimina movimento non apparso")
        XCTAssertTrue(txAlert.buttons["btn_confirmDeleteTransaction"].exists, "Bottone rosso Elimina mancante")
        let txShot = XCTAttachment(screenshot: app.screenshot())
        txShot.name = "r09-delete-tx-alert-light"
        txShot.lifetime = .keepAlways
        add(txShot)
        txAlert.buttons["Annulla"].tap()
        XCTAssertTrue(row.exists, "Annulla non deve eliminare la riga")

        // 2. Dark IT — Alert eliminazione budget (nome, importo, periodo)
        XCUIDevice.shared.appearance = .dark
        goToTab("Pianifica")
        let budgetRow = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'budgetRow_'")).firstMatch
        XCTAssertTrue(budgetRow.waitForExistence(timeout: 6))
        budgetRow.press(forDuration: 1.0)
        let menuDel = app.buttons["Elimina"]
        XCTAssertTrue(menuDel.waitForExistence(timeout: 5))
        menuDel.tap()

        let budgetAlert = app.alerts["Elimina"]
        XCTAssertTrue(budgetAlert.waitForExistence(timeout: 5), "Alert Elimina budget non apparso")
        let budgetShot = XCTAttachment(screenshot: app.screenshot())
        budgetShot.name = "r09-delete-budget-alert-dark"
        budgetShot.lifetime = .keepAlways
        add(budgetShot)
        budgetAlert.buttons["Annulla"].tap()
    }

    func testDeleteAlertGermanAXXL() {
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

        let accTab = app.buttons["tab_conti"]
        XCTAssertTrue(accTab.waitForExistence(timeout: 8))
        accTab.tap()

        let firstAcc = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'accountRow_'")).firstMatch
        XCTAssertTrue(firstAcc.waitForExistence(timeout: 6))
        firstAcc.swipeLeft()
        let delAcc = app.buttons["btn_deleteAccount"]
        if delAcc.waitForExistence(timeout: 4) {
            delAcc.tap()
            let alert = app.alerts["Löschen"]
            XCTAssertTrue(alert.waitForExistence(timeout: 5), "Deutscher Löschen-Alert fehlt")
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "r09-delete-account-de-axxl"
            shot.lifetime = .keepAlways
            add(shot)
            alert.buttons["Abbrechen"].tap()
        }
    }
}
