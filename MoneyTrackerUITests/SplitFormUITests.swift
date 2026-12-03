import XCTest

@MainActor
final class SplitFormUITests: MoneyTrackerUITestCase {

    func testSplitValidationBlocksInvalidQuotes() throws {
        openSplitForm(amount: "80", name: uniqueName("BloccoSplit"))
        setTextField("tf_split_quota", to: "45")
        dismissKeyboard()

        let save = app.buttons["btn_saveTransaction"]
        XCTAssertFalse(save.isEnabled, "La somma delle quote sopra la spesa deve bloccare il salvataggio")
        XCTAssertTrue(app.descendants(matching: .any)["split_validation_error"].exists)

        setTextField("tf_split_owed_0", to: "-1")
        dismissKeyboard()
        XCTAssertFalse(save.isEnabled)
        XCTAssertTrue(app.descendants(matching: .any)["split_validation_error"].exists)
    }

    func testSplitAndTransactionSaveTogetherAndCanBeRemoved() throws {
        goToTab("Movimenti")
        openTransactionsSection("Tutti")
        clearTransactionFilters()
        let name = uniqueName("SplitAtomico")
        tapFAB(menuItem: "fabMenu_addTransaction")
        enterTransactionField("tf_amount", text: "80")
        enterTransactionField("tf_name", text: name)
        app.buttons["split_type_split"].tap()
        enterTransactionField("tf_split_person_0", text: "Marco")
        enterTransactionField("tf_split_person_1", text: "Anna")

        saveTransactionForm()
        let row = scrollToTransactionRow(named: name)
        XCTAssertTrue(row.waitForExistence(timeout: 5))

        row.tap()
        let editFromDetail = app.buttons["btn_splitDetail_editTop"]
        XCTAssertTrue(editFromDetail.waitForExistence(timeout: 5), "Pulsante Modifica del dettaglio credito non trovato")
        editFromDetail.tap()
        XCTAssertTrue(app.buttons["split_type_split"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["tf_split_person_0"].value as? String, "Marco")
        XCTAssertEqual(app.textFields["tf_split_person_1"].value as? String, "Anna")
        XCTAssertEqual(app.staticTexts["split_people_count"].label, "3")

        app.buttons["btn_remove_split"].tap()
        XCTAssertTrue(app.buttons["split_type_normal"].waitForExistence(timeout: 3))
        saveTransactionForm()
        let savedRow = scrollToTransactionRow(named: name)
        XCTAssertTrue(savedRow.waitForExistence(timeout: 5))
        savedRow.tap()
        XCTAssertFalse(app.textFields["tf_split_person_0"].exists)
        app.buttons["btn_cancelAddTransaction"].tap()
        swipeToDeleteTransaction(named: name)
    }

    /// Il tema scuro si attiva da terminale con `xcrun simctl ui <id> appearance dark`
    /// prima di lanciare questo test (`-uiuserinterfacestyle` non cambia il tema nel simulatore).
    func testApprovedSplitFormScreenshotsLightAndDark() throws {
        let appearance = XCUIDevice.shared.appearance == .dark ? "dark" : "light"

        openSplitForm(amount: "80,00", name: "Cena pizzeria")
        fillParticipantName(0, with: "Marco")
        fillParticipantName(1, with: "Anna")
        dismissKeyboard()
        scrollSplitPanelIntoView(target: app.textFields["tf_split_owed_1"])
        XCTAssertTrue(app.staticTexts["split_receivable_amount"].isHittable, "Il pannello divisione non è visibile nello screenshot 01")
        XCTAssertEqual(app.textFields["tf_split_owed_0"].value as? String, "26,66")
        XCTAssertEqual(app.textFields["tf_split_owed_1"].value as? String, "26,66")
        XCTAssertTrue(app.staticTexts["split_user_share"].label.contains("26,68"))
        attachScreenshot("01-form-pari-\(appearance)")

        setTextField("tf_split_quota", to: "30")
        dismissKeyboard()
        setTextField("tf_split_owed_1", to: "25")
        dismissKeyboard()
        scrollSplitPanelIntoView(target: app.textFields["tf_split_owed_1"])
        XCTAssertTrue(app.buttons["btn_split_equal_parts"].exists, "Modalità personalizzata non attiva nello screenshot 02")
        XCTAssertEqual(app.textFields["tf_split_owed_0"].value as? String, "30,00")
        XCTAssertEqual(app.textFields["tf_split_owed_1"].value as? String, "25,00")
        XCTAssertTrue(app.staticTexts["split_user_share"].label.contains("25,00"))
        attachScreenshot("02-form-personalizzata-\(appearance)")

        setTextField("tf_split_owed_0", to: "45")
        setTextField("tf_split_owed_1", to: "40")
        fillParticipantName(1, with: "Marco")
        app.buttons["split_people_increment"].tap()
        setTextField("tf_split_owed_2", to: "12,5a")
        dismissKeyboard()
        scrollSplitPanelIntoView(target: app.descendants(matching: .any)["split_validation_error"])
        XCTAssertEqual(app.textFields["tf_split_owed_0"].value as? String, "45,00")
        XCTAssertEqual(app.textFields["tf_split_owed_1"].value as? String, "40,00")
        XCTAssertEqual(app.textFields["tf_split_owed_2"].value as? String, "12,5a")
        XCTAssertTrue(app.descendants(matching: .any)["split_duplicate_warning"].exists)
        let errorBox = app.descendants(matching: .any)["split_validation_error"]
        XCTAssertTrue(errorBox.exists, "Riquadro d'errore non visibile")
        XCTAssertFalse(app.staticTexts["split_user_share"].label.contains("-"), "La quota utente non deve essere negativa in errore")
        XCTAssertFalse(app.buttons["btn_saveTransaction"].isEnabled)
        attachScreenshot("03-form-errori-\(appearance)")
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
        field.tap()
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
            let toolbarDone = app.toolbars.buttons.matching(
                NSPredicate(format: "label == 'Fine' OR label == 'Done' OR label == 'Fertig'")
            ).firstMatch
            if toolbarDone.exists && app.frame.intersects(toolbarDone.frame) {
                toolbarDone.tap()
                return
            }
        }
        let focusedField = app.textFields.matching(NSPredicate(format: "hasKeyboardFocus == true")).firstMatch
        if focusedField.exists {
            focusedField.typeText("\n")
        }
    }

    private func scrollUntilHittable(_ element: XCUIElement) {
        let scroll = verticalFormScrollView()
        let windowHeight = app.windows.element(boundBy: 0).frame.height
        for _ in 0..<8 {
            if element.isHittable && element.frame.minY >= 100 && element.frame.maxY <= windowHeight - 80 {
                return
            }
            if element.frame.minY < 100 {
                dragForm(scroll, scrollDown: false)
            } else {
                dragForm(scroll, scrollDown: true)
            }
        }
    }

    private func scrollSplitPanelIntoView(target: XCUIElement) {
        let summary = app.staticTexts["split_receivable_amount"]
        let scroll = verticalFormScrollView()
        let windowHeight = app.windows.element(boundBy: 0).frame.height
        XCTAssertTrue(summary.waitForExistence(timeout: 5), "Riepilogo divisione non trovato")
        for _ in 0..<12 {
            let summaryVisible = summary.isHittable && summary.frame.minY >= 90 && summary.frame.minY <= 420
            let targetVisible = target.exists && target.frame.maxY <= windowHeight - 24 && target.frame.minY >= 90
            if summaryVisible && targetVisible { return }
            if summary.frame.minY < 90 {
                dragForm(scroll, scrollDown: false, fine: targetVisible)
            } else if target.exists && target.frame.maxY > windowHeight - 24 {
                dragForm(scroll, scrollDown: true, fine: summaryVisible)
            } else {
                dragForm(scroll, scrollDown: true, fine: false)
            }
        }
        XCTAssertTrue(summary.isHittable || target.isHittable, "Il pannello divisione non è visibile")
    }

    private func dragForm(_ scroll: XCUIElement, scrollDown: Bool, fine: Bool = false) {
        let startY: CGFloat = scrollDown ? (fine ? 0.58 : 0.72) : (fine ? 0.42 : 0.30)
        let endY: CGFloat = scrollDown ? (fine ? 0.42 : 0.32) : (fine ? 0.58 : 0.70)
        let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startY))
        let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: endY))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    private func verticalFormScrollView() -> XCUIElement {
        let scroll = app.scrollViews["transaction_form_scroll"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 5), "ScrollView del form non trovato")
        return scroll
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
