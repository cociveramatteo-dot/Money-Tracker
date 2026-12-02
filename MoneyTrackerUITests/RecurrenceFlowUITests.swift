import XCTest

final class RecurrenceFlowUITests: MoneyTrackerUITestCase {
    func testDeleteMonthlyFixedSeriesFromMovementMenuAllScopes() throws {
        for (index, scope) in ["Tutte", "Solo questa", "Questa e le successive"].enumerated() {
            goToTab("Movimenti")
            tapFAB(menuItem: "fabMenu_addTransaction")
            let name = uniqueName("DeleteFixed")
            app.textFields["tf_amount"].tap()
            app.textFields["tf_amount"].typeText("24")
            app.textFields["tf_name"].tap()
            app.textFields["tf_name"].typeText(name)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)))
            app.switches["toggle_isFixed"].tap()
            // Enabling Fissa makes the transaction planned (isDone = false).
            let recurringSegment = app.buttons["split_type_recurring"]
            XCTAssertTrue(recurringSegment.waitForExistence(timeout: 5))
            recurringSegment.tap()
            let picker = app.buttons["picker_recurrence"]
            XCTAssertTrue(picker.waitForExistence(timeout: 5))
            if !picker.label.contains("Mensile") {
                picker.tap()
                app.buttons["Mensile"].firstMatch.tap()
            }
            saveTransactionForm()
            let row = scrollToStaticText(beginningWith: name)
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            row.press(forDuration: 1.2)
            // Both menu entry points must lead to a responsive recurrence editor.
            app.buttons[index == 1 ? "Ricorrenza" : "Elimina"].tap()
            XCTAssertTrue(app.buttons["recurrence_scope"].waitForExistence(timeout: 5))
            app.buttons["recurrence_scope"].tap()
            app.buttons[scope].tap()
            for _ in 0..<5 {
                if app.buttons["Elimina"].isHittable { break }
                app.swipeUp()
            }
            app.buttons["Elimina"].tap()
            let confirmDel = app.alerts.buttons["btn_confirmDeleteRecurrence"].firstMatch
            XCTAssertTrue(confirmDel.waitForExistence(timeout: 5), "Alert Elimina ricorrenza non apparso")
            confirmDel.tap()
            XCTAssertTrue(app.buttons["fabButton"].waitForExistence(timeout: 5))
            XCTAssertTrue(NSPredicate(format: "exists == false").evaluate(with: row) ||
                XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: row)], timeout: 5) == .completed, "Scope \(scope): selected planned copy must disappear")
            // A real tap after deletion also detects a stuck main thread / lingering sheet.
            goToTab("Home")
            goToTab("Movimenti")
        }
    }

    /// «Salta mese» e «Termina…» cambiano la serie senza passare da «Salva»: chiedono conferma (S-38).
    func testSkipMonthAsksConfirmationAndCanBeCancelled() throws {
        goToTab("Movimenti")
        tapFAB(menuItem: "fabMenu_addTransaction")
        let name = uniqueName("SkipMonth")
        app.textFields["tf_amount"].tap()
        app.textFields["tf_amount"].typeText("18")
        app.textFields["tf_name"].tap()
        app.textFields["tf_name"].typeText(name)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)))
        app.switches["toggle_isFixed"].tap()
        let recurringSegment = app.buttons["split_type_recurring"]
        XCTAssertTrue(recurringSegment.waitForExistence(timeout: 5))
        recurringSegment.tap()
        let picker = app.buttons["picker_recurrence"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        if !picker.label.contains("Mensile") {
            picker.tap()
            app.buttons["Mensile"].firstMatch.tap()
        }
        saveTransactionForm()
        let row = scrollToStaticText(beginningWith: name)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.press(forDuration: 1.2)
        app.buttons["Ricorrenza"].tap()
        XCTAssertTrue(app.buttons["recurrence_scope"].waitForExistence(timeout: 5))
        for _ in 0..<5 {
            if app.buttons["Salta mese"].isHittable { break }
            app.swipeUp()
        }
        // 1) Annulla: dopo R-09 la conferma è un alert centrato; «Annulla» lo chiude e l'editor resta aperto.
        app.buttons["Salta mese"].tap()
        let confirm = app.alerts.buttons["Salta mese"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "«Salta mese» deve chiedere conferma")
        let cancel = app.alerts.buttons["Annulla"]
        XCTAssertTrue(cancel.exists, "L'alert «Salta mese» deve offrire Annulla")
        cancel.tap()
        XCTAssertTrue(NSPredicate(format: "exists == false").evaluate(with: confirm) ||
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: confirm)], timeout: 5) == .completed)
        XCTAssertTrue(app.buttons["recurrence_scope"].exists, "Dopo aver annullato l'editor resta aperto")
        // 2) Conferma: l'editor si chiude.
        app.buttons["Salta mese"].tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.buttons["fabButton"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["recurrence_scope"].exists)
        goToTab("Home")
        goToTab("Movimenti")
    }

    func testNonRecurringEditCannotCreateSeries() throws {
        goToTab("Movimenti")
        openTransactionsSection("Tutti")
        // Use a known non-recurring demo expense; creation is covered separately.
        let row = scrollToStaticText(beginningWith: "Supermercato")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.textFields["tf_name"].waitForExistence(timeout: 5))
        app.swipeUp()
        XCTAssertFalse(app.buttons["picker_recurrence"].exists)
        XCTAssertFalse(app.buttons["recurrence_scope"].exists)
        app.buttons["btn_cancelAddTransaction"].tap()
    }

    func testCreateEditAndDeleteScheduledSeries() throws {
        goToTab("Movimenti")
        tapFAB(menuItem: "fabMenu_addTransaction")
        let name = uniqueName("Recurring")
        app.textFields["tf_amount"].tap()
        app.textFields["tf_amount"].typeText("24")
        app.textFields["tf_name"].tap()
        app.textFields["tf_name"].typeText(name)
        // Drag above the software keyboard so swipe typing cannot alter the name.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)))
        let recurringSegment = app.buttons["split_type_recurring"]
        XCTAssertTrue(recurringSegment.waitForExistence(timeout: 5))
        recurringSegment.tap()
        let picker = app.buttons["picker_recurrence"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        if !picker.label.contains("Mensile") {
            picker.tap()
            app.buttons["Mensile"].firstMatch.tap()
        }
        saveTransactionForm()
        let row = scrollToStaticText(beginningWith: name)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Ricorrenza"))

        // R-01: toccare direttamente un movimento ricorrente apre l'editor delle ricorrenze (con Ambito, Salta mese, Termina, Elimina), non il form normale.
        row.tap()
        let directScope = app.buttons["recurrence_scope"]
        XCTAssertTrue(directScope.waitForExistence(timeout: 5), "Il tocco su un movimento ricorrente deve aprire RecurrenceEditorView")
        directScope.tap()
        app.buttons["Tutte"].tap()
        app.swipeUp()
        app.buttons["recurrence_category"].tap()
        let casaChoice = app.collectionViews.buttons["Casa"]
        XCTAssertTrue(casaChoice.waitForExistence(timeout: 5))
        if !casaChoice.isHittable { app.collectionViews.buttons["Altro"].swipeDown() }
        casaChoice.tap()
        app.navigationBars.buttons["Salva"].tap()

        XCTAssertTrue(scrollToStaticText(beginningWith: name).waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.buttons["recurrence_scope"].waitForExistence(timeout: 5))
        // Category is editable with Solo questa too; its override must survive reopening.
        app.swipeUp()
        app.buttons["recurrence_category"].tap()
        let singleCategory = app.collectionViews.buttons["Salute"]
        XCTAssertTrue(singleCategory.waitForExistence(timeout: 5))
        if !singleCategory.isHittable { app.collectionViews.buttons["Altro"].swipeDown() }
        singleCategory.tap()
        app.navigationBars.buttons["Salva"].tap()

        XCTAssertTrue(scrollToStaticText(beginningWith: name).waitForExistence(timeout: 5))
        row.tap()
        let scope = app.buttons["recurrence_scope"]
        XCTAssertTrue(scope.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["recurrence_category"].label.contains("Salute"))
        scope.tap()
        app.buttons["Tutte"].tap()
        // The series rule still has Casa from the Tutte edit above.
        XCTAssertTrue(app.buttons["recurrence_category"].label.contains("Casa"))
        let field = app.textFields["recurrence_name"]
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: name.count))
        field.typeText(name + "Updated")
        // Bring the category row above the keyboard before opening its menu.
        app.swipeUp()
        let categoryPicker = app.buttons["recurrence_category"]
        XCTAssertTrue(categoryPicker.isHittable)
        categoryPicker.tap()
        let categoryChoice = app.collectionViews.buttons["Salute"]
        XCTAssertTrue(categoryChoice.waitForExistence(timeout: 5))
        if !categoryChoice.isHittable {
            app.collectionViews.buttons["Altro"].swipeDown()
        }
        XCTAssertTrue(categoryChoice.isHittable, app.debugDescription)
        categoryChoice.tap()
        XCTAssertTrue(categoryPicker.label.contains("Salute"))
        app.navigationBars.buttons["Salva"].tap()

        let updatedRow = scrollToStaticText(beginningWith: name + "Updated")
        XCTAssertTrue(updatedRow.waitForExistence(timeout: 5))
        updatedRow.tap()
        XCTAssertTrue(app.buttons["recurrence_scope"].waitForExistence(timeout: 5))
        app.buttons["recurrence_scope"].tap()
        app.buttons["Tutte"].tap()
        XCTAssertTrue(app.buttons["recurrence_category"].label.contains("Salute"))
        for _ in 0..<4 {
            if app.buttons["Elimina"].exists && app.buttons["Elimina"].isHittable { break }
            app.swipeUp()
        }
        app.buttons["Elimina"].tap()
        let confirmDel2 = app.alerts.buttons["btn_confirmDeleteRecurrence"].firstMatch
        XCTAssertTrue(confirmDel2.waitForExistence(timeout: 5), "Alert Elimina ricorrenza non apparso")
        confirmDel2.tap()
        // Deletion preserves completed history, but the surviving copy has no active series.
        XCTAssertTrue(scrollToStaticText(beginningWith: name + "Updated").waitForExistence(timeout: 5))
        XCTAssertTrue(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "NOT (label CONTAINS %@)", "Ricorrenza"), object: updatedRow)], timeout: 5) == .completed)
        goToTab("Home")
    }

    /// R-01 regressione: toccando una ricorrenza recente anche dalla Home si apre l'editor ricorrenze.
    func testTapRecurringMovementFromHomeOpensRecurrenceEditor() throws {
        goToTab("Home")
        let name = uniqueName("HomeRecur")
        tapFAB(menuItem: "fabMenu_addTransaction")
        enterTransactionField("tf_amount", text: "19")
        enterTransactionField("tf_name", text: name)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)))
        let recurringSegment = app.buttons["split_type_recurring"]
        XCTAssertTrue(recurringSegment.waitForExistence(timeout: 5))
        recurringSegment.tap()
        saveTransactionForm()

        let homeRow = scrollToStaticText(beginningWith: name)
        XCTAssertTrue(homeRow.waitForExistence(timeout: 5), "La ricorrenza creata deve comparire in Ultimi movimenti")
        homeRow.tap()
        XCTAssertTrue(app.buttons["recurrence_scope"].waitForExistence(timeout: 5), "Il tocco da Home su una ricorrenza deve aprire RecurrenceEditorView")
        app.navigationBars.buttons["Annulla"].tap()
    }
}
