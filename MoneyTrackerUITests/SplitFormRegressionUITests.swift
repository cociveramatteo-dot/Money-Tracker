import XCTest

@MainActor
final class SplitFormRegressionUITests: MoneyTrackerUITestCase {

    func testEqualSharesRecalculateAboveOneThousandWhenParticipantCountChanges() {
        openSplitForm(amount: "1200", name: uniqueName("SplitMigliaia"))
        dismissKeyboard()

        let count = app.staticTexts["split_people_count"]
        let share = app.textFields["tf_split_owed_0"]
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        scrollUntilHittable(count)
        XCTAssertEqual(count.label, "3")
        XCTAssertEqual(share.value as? String, "400,00")
        XCTAssertTrue(app.staticTexts["split_receivable_amount"].label.contains("800,00"))
        XCTAssertTrue(app.staticTexts["split_user_share"].label.contains("400,00"))

        let increment = app.buttons["split_people_increment"]
        scrollUntilHittable(increment)
        increment.tap()
        XCTAssertEqual(count.label, "4")
        XCTAssertEqual(share.value as? String, "300,00")
        XCTAssertTrue(app.staticTexts["split_receivable_amount"].label.contains("900,00"))
        XCTAssertTrue(app.staticTexts["split_user_share"].label.contains("300,00"))

        let decrement = app.buttons["split_people_decrement"]
        scrollUntilHittable(decrement)
        decrement.tap()
        XCTAssertEqual(count.label, "3")
        XCTAssertEqual(share.value as? String, "400,00")
    }

    func testRecentNamesAppearInEqualModeAndFillParticipant() {
        let firstExpense = uniqueName("SplitRecenti")
        openSplitForm(amount: "60", name: firstExpense)
        fillParticipantName(0, with: "Giulia")
        fillParticipantName(1, with: "Luca")
        dismissKeyboard()
        saveTransactionForm()
        XCTAssertTrue(scrollToTransactionRow(named: firstExpense).waitForExistence(timeout: 5))

        openSplitForm(amount: "90", name: uniqueName("SplitRecenti2"))
        dismissKeyboard()
        let recentChip = app.buttons["split_recent_Giulia"]
        scrollUntilHittable(recentChip)
        XCTAssertTrue(recentChip.waitForExistence(timeout: 5), "I nomi usati di recente devono comparire anche in parti uguali")
        recentChip.tap()
        XCTAssertEqual(app.textFields["tf_split_person_0"].value as? String, "Giulia")
        app.buttons["btn_cancelAddTransaction"].tap()
    }

    func testSplitFormErrorsShowDetailAndPreventNegativeUserShare() {
        openSplitForm(amount: "80", name: "Cena pizzeria")
        fillParticipantName(0, with: "Marco")
        fillParticipantName(1, with: "Anna")
        dismissKeyboard()

        setTextField("tf_split_quota", to: "30")
        dismissKeyboard()
        setTextField("tf_split_owed_0", to: "45")
        setTextField("tf_split_owed_1", to: "40")
        fillParticipantName(1, with: "Marco")
        let increment = app.buttons["split_people_increment"]
        scrollUntilHittable(increment)
        increment.tap()
        setTextField("tf_split_owed_2", to: "12,5a")
        dismissKeyboard()

        let errorBox = app.descendants(matching: .any)["split_validation_error"]
        scrollUntilHittable(errorBox)
        XCTAssertTrue(app.descendants(matching: .any)["split_duplicate_warning"].exists)
        XCTAssertTrue(errorBox.exists)
        XCTAssertFalse(app.staticTexts["split_user_share"].label.contains("-"))
        XCTAssertFalse(app.buttons["btn_saveTransaction"].isEnabled)
        XCTAssertFalse(app.buttons["btn_saveTransactionTop"].isEnabled)
    }

    private func openSplitForm(amount: String, name: String) {
        goToTab("Movimenti")
        openTransactionsSection("Tutti")
        clearTransactionFilters()
        tapFAB(menuItem: "fabMenu_addTransaction")
        enterTransactionField("tf_amount", text: amount)
        enterTransactionField("tf_name", text: name)
        app.buttons["split_type_split"].tap()
    }

    private func fillParticipantName(_ index: Int, with name: String) {
        let field = app.textFields["tf_split_person_\(index)"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        scrollUntilHittable(field)
        replaceText(in: field, with: name)
    }

    private func setTextField(_ identifier: String, to value: String) {
        let field = app.textFields[identifier]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Campo \(identifier) non trovato")
        scrollUntilHittable(field)
        replaceText(in: field, with: value)
    }

    private func replaceText(in field: XCUIElement, with value: String) {
        let focused = NSPredicate(format: "hasKeyboardFocus == true")
        for _ in 0..<3 {
            field.tap()
            if XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: focused, object: field)], timeout: 2) == .completed { break }
        }
        field.typeKey("a", modifierFlags: .command)
        field.typeText(value)
    }

    private func dismissKeyboard() {
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists && app.frame.intersects(keyboard.frame) {
            let done = keyboard.buttons.matching(
                NSPredicate(format: "identifier == 'Done' OR label == 'Fine' OR label == 'Fertig'")
            ).firstMatch
            if done.exists && app.frame.intersects(done.frame) {
                done.tap()
                return
            }
        }
        let focusedField = app.textFields.matching(NSPredicate(format: "hasKeyboardFocus == true")).firstMatch
        if focusedField.exists {
            focusedField.typeText("\n")
        }
    }

    private func scrollUntilHittable(_ element: XCUIElement) {
        let scroll = app.scrollViews["transaction_form_scroll"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        let windowHeight = app.windows.element(boundBy: 0).frame.height
        for _ in 0..<8 {
            if element.isHittable && element.frame.minY >= 100 && element.frame.maxY <= windowHeight - 60 {
                return
            }
            let scrollDown = !element.exists || element.frame.minY >= 100
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: scrollDown ? 0.72 : 0.30))
            let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: scrollDown ? 0.32 : 0.70))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
    }
}
