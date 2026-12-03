import XCTest

final class SplitCreditsR12UITests: MoneyTrackerUITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(language: String = "it", locale: String = "it", size: String = "UICTContentSizeCategoryL", dark: Bool = false) {
        XCUIDevice.shared.appearance = dark ? .dark : .light
        app.launchArguments = [
            "--uitesting",
            "-AppleLanguages", "(\(language))",
            "-AppleLocale", locale,
            "-UIPreferredContentSizeCategoryName", size,
        ]
        app.launch()
    }

    @MainActor
    private func saveShot(_ name: String) {
        let att = XCTAttachment(screenshot: app.screenshot())
        att.name = name
        att.lifetime = .keepAlways
        add(att)
    }

    @MainActor
    func testSplitCreditsContextMenuAndSwipeActionsIT() throws {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }
        launch(language: "it", locale: "it", size: "UICTContentSizeCategoryL", dark: false)

        goToTab("Movimenti")
        openTransactionsSection("Da rimborsare")

        let firstRow = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'splitFilter_row_'"))
            .firstMatch
        XCTAssertTrue(firstRow.waitForExistence(timeout: 8), "Nessuna riga trovata in Da rimborsare")
        saveShot("r12-list-it-light")

        // 1) Tap normale apre SplitDetailView
        firstRow.tap()
        XCTAssertTrue(app.staticTexts["splitDetail_expenseName"].waitForExistence(timeout: 5), "Tap su riga Da rimborsare deve aprire il dettaglio")
        navigateBack()
        XCTAssertTrue(firstRow.waitForExistence(timeout: 5))

        // 2) Long press apre context menu con Modifica, Pianificato/Conferma, Elimina
        firstRow.press(forDuration: 1.0)
        let editMenuBtn = app.buttons["btn_splitFilterEdit"].firstMatch
        XCTAssertTrue(editMenuBtn.waitForExistence(timeout: 5), "Voce Modifica assente nel context menu")
        XCTAssertTrue(app.buttons["btn_splitFilterToggleDone"].firstMatch.exists, "Voce Pianificato/Conferma assente nel context menu per spesa non fissa")
        XCTAssertTrue(app.buttons["btn_splitFilterDelete"].firstMatch.exists, "Voce Elimina assente nel context menu")
        saveShot("r12-context-menu-it-light")

        // 3) Modifica apre AddTransactionView
        editMenuBtn.tap()
        let saveTx = app.buttons["btn_saveTransaction"].firstMatch
        XCTAssertTrue(saveTx.waitForExistence(timeout: 5), "Modifica deve aprire AddTransactionView")
        let cancelBtn = app.buttons["Annulla"].firstMatch
        XCTAssertTrue(cancelBtn.waitForExistence(timeout: 3))
        cancelBtn.tap()
        XCTAssertTrue(firstRow.waitForExistence(timeout: 5))

        // 4) Lo stesso swipe mostra entrambe le azioni sulle spese non fisse.
        firstRow.swipeLeft()
        let swipeEdit = app.buttons["btn_splitFilterEdit"].firstMatch
        let swipeDel = app.buttons["btn_splitFilterDelete"].firstMatch
        XCTAssertTrue(swipeEdit.waitForExistence(timeout: 5), "Swipe sinistra Modifica non trovato")
        XCTAssertTrue(swipeDel.isHittable, "Swipe sinistra Elimina non trovato")
        saveShot("r27-swipe-edit-delete-it-light")
        swipeEdit.tap()
        XCTAssertTrue(saveTx.waitForExistence(timeout: 5), "Lo swipe Modifica deve aprire l’editor")
        cancelBtn.tap()
        XCTAssertTrue(firstRow.waitForExistence(timeout: 5))
        firstRow.swipeLeft()
        XCTAssertTrue(swipeDel.waitForExistence(timeout: 5))
        swipeDel.tap()

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "Elimina deve aprire alert di conferma")
        let cancelAlert = alert.buttons["Annulla"].firstMatch
        if cancelAlert.exists { cancelAlert.tap() }
    }

    @MainActor
    func testSplitCreditsDarkGermanXL() throws {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }
        launch(language: "de", locale: "de_DE", size: "UICTContentSizeCategoryAccessibilityLarge", dark: true)

        goToTab("Movimenti")
        openTransactionsSection("Da rimborsare")

        let firstRow = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'splitFilter_row_'"))
            .firstMatch
        XCTAssertTrue(firstRow.waitForExistence(timeout: 8))
        saveShot("r12-list-de-dark-xl")
    }
}
