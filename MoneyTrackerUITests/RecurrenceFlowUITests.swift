import XCTest

final class RecurrenceFlowUITests: MoneyTrackerUITestCase {
    func testDeleteMonthlyFixedSeriesFromMovementMenuAllScopes() throws {
        let scopes = [("Tutte", "tutte le sue occorrenze pianificate"),
                      ("Solo questa", "solo l’occorrenza"),
                      ("Questa e le successive", "incluso")]
        for (index, pair) in scopes.enumerated() {
            let (scope, detail) = pair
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
            tapRecurrenceAction("btn_deleteRecurrence")
            let confirmDel = checkDeletionAlert(name: name, detail: detail, screenshot: "r28-delete-\(index)")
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
        tapRecurrenceAction("btn_skipMonth")
        let confirm = checkDeletionAlert(name: name, detail: "Saltare le occorrenze", screenshot: "r28-skip-month")
        cancelDeletionAlert(confirm)
        tapRecurrenceAction("btn_skipMonth")
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.buttons["fabButton"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["recurrence_scope"].exists)
        goToTab("Home")
        goToTab("Movimenti")
    }

    func testTerminationAlertsDescribeInclusiveAndExclusiveDate() {
        goToTab("Movimenti")
        openTransactionsSection("Ricorrenti")
        enterTransactionField("tf_searchTransactions", text: "Bolletta Enel\n")
        let series = app.buttons["editRecurrence_Bolletta Enel"]
        XCTAssertTrue(series.waitForExistence(timeout: 5))
        series.tap()
        XCTAssertTrue(app.buttons["recurrence_scope"].waitForExistence(timeout: 5))

        tapRecurrenceAction("btn_terminateFrom")
        let from = checkDeletionAlert(name: "Bolletta Enel", detail: "incluso", screenshot: "r28-terminate-from")
        cancelDeletionAlert(from)

        tapRecurrenceAction("btn_terminateAfter")
        let after = checkDeletionAlert(name: "Bolletta Enel", detail: "mantenendo questa occorrenza", screenshot: "r28-terminate-after")
        cancelDeletionAlert(after)
        app.navigationBars.buttons["Annulla"].tap()
        XCTAssertTrue(series.waitForExistence(timeout: 5))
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
        tapRecurrenceAction("btn_deleteRecurrence")
        let confirmDel2 = app.alerts.buttons["btn_confirmDeleteRecurrence"].firstMatch
        XCTAssertTrue(confirmDel2.waitForExistence(timeout: 5), "Alert Elimina ricorrenza non apparso")
        confirmDel2.tap()
        // Deletion preserves completed history, but the surviving copy has no active series.
        XCTAssertTrue(scrollToStaticText(beginningWith: name + "Updated").waitForExistence(timeout: 5))
        XCTAssertTrue(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "NOT (label CONTAINS %@)", "Ricorrenza"), object: updatedRow)], timeout: 5) == .completed)
        goToTab("Home")
    }

    func testRecentHomeExcludesRecurringCopyStillEditableFromMovements() throws {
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

        let recent = app.staticTexts["Ultimi movimenti"]
        for _ in 0..<6 where !recent.isHittable { app.swipeUp() }
        XCTAssertTrue(recent.isHittable)
        XCTAssertFalse(transactionRow(named: name).exists, "Ultimi movimenti deve escludere le occorrenze")
        goToTab("Movimenti")
        let row = scrollToStaticText(beginningWith: name)
        XCTAssertTrue(row.isHittable)
        row.tap()
        XCTAssertTrue(app.buttons["recurrence_scope"].waitForExistence(timeout: 5))
        app.navigationBars.buttons["Annulla"].tap()
    }
    private func tapRecurrenceAction(_ id: String) {
        let button = app.buttons[id].firstMatch
        for _ in 0..<6 where !button.isHittable { app.swipeUp() }
        XCTAssertTrue(button.isHittable)
        button.tap()
    }

    private func checkDeletionAlert(name: String, detail: String, screenshot: String) -> XCUIElement {
        let alert = app.alerts.firstMatch
        let confirm = alert.buttons["btn_confirmDeleteRecurrence"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts["Elimina"].exists)
        XCTAssertTrue(alert.buttons["Annulla"].exists)
        let message = alert.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(message.exists)
        XCTAssertTrue(message.label.contains(detail))
        XCTAssertNotNil(message.label.rangeOfCharacter(from: .decimalDigits))

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = screenshot
        attachment.lifetime = .keepAlways
        add(attachment)
        return confirm
    }

    private func cancelDeletionAlert(_ confirm: XCUIElement) {
        app.alerts.buttons["Annulla"].firstMatch.tap()
        XCTAssertTrue(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: confirm)], timeout: 5) == .completed)
        XCTAssertTrue(app.navigationBars["Ricorrenza"].waitForExistence(timeout: 5), "Dopo Annulla l’editor deve restare aperto")
    }

}
