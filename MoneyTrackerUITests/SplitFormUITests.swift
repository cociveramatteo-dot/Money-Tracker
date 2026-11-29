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
        let row = transactionRow(named: name)
        XCTAssertTrue(row.waitForExistence(timeout: 5))

        row.tap()
        XCTAssertTrue(app.buttons["split_type_split"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["tf_split_person_0"].value as? String, "Marco")
        XCTAssertEqual(app.textFields["tf_split_person_1"].value as? String, "Anna")
        XCTAssertEqual(app.staticTexts["split_people_count"].label, "3")

        app.buttons["btn_remove_split"].tap()
        XCTAssertTrue(app.buttons["split_type_normal"].waitForExistence(timeout: 3))
        saveTransactionForm()
        let savedRow = transactionRow(named: name)
        XCTAssertTrue(savedRow.waitForExistence(timeout: 5))
        savedRow.tap()
        XCTAssertFalse(app.textFields["tf_split_person_0"].exists)
        app.buttons["btn_cancelAddTransaction"].tap()
        swipeToDeleteTransaction(named: name)
    }

    func testApprovedSplitFormScreenshotsLightAndDark() throws {
        for appearance in ["Light", "Dark"] {
            launchAppearance(appearance)

            openSplitForm(amount: "80,00", name: "Cena pizzeria")
            fillParticipantName(0, with: "Marco")
            fillParticipantName(1, with: "Anna")
            dismissKeyboard()
            scrollFormToTop()
            XCTAssertEqual(app.textFields["tf_split_owed_0"].value as? String, "26,66")
            XCTAssertEqual(app.textFields["tf_split_owed_1"].value as? String, "26,66")
            attachScreenshot("01-form-pari-\(appearance.lowercased())")

            setTextField("tf_split_quota", to: "30")
            dismissKeyboard()
            setTextField("tf_split_owed_1", to: "25")
            dismissKeyboard()
            scrollSplitPanelIntoView()
            XCTAssertEqual(app.textFields["tf_split_owed_0"].value as? String, "30,00")
            XCTAssertEqual(app.textFields["tf_split_owed_1"].value as? String, "25,00")
            attachScreenshot("02-form-personalizzata-\(appearance.lowercased())")

            setTextField("tf_split_owed_0", to: "46")
            setTextField("tf_split_owed_1", to: "45")
            app.buttons["split_people_increment"].tap()
            setTextField("tf_split_owed_1", to: "40")
            fillParticipantName(1, with: "Marco")
            setTextField("tf_split_owed_2", to: "-1")
            dismissKeyboard()
            scrollSplitPanelIntoView()
            XCTAssertEqual(app.textFields["tf_split_owed_0"].value as? String, "46,00")
            XCTAssertEqual(app.textFields["tf_split_owed_1"].value as? String, "40,00")
            XCTAssertEqual(app.textFields["tf_split_owed_2"].value as? String, "-1")
            attachScreenshot("03-form-errori-\(appearance.lowercased())")
        }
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
        replaceText(in: field, with: name)
    }

    private func setTextField(_ identifier: String, to value: String) {
        let field = app.textFields[identifier]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Campo \(identifier) non trovato")
        replaceText(in: field, with: value)
    }

    private func replaceText(in field: XCUIElement, with value: String) {
        field.tap()
        field.typeKey("a", modifierFlags: .command)
        field.typeText(value)
    }

    private func dismissKeyboard() {
        let done = app.keyboards.buttons.matching(
            NSPredicate(format: "identifier == 'Done'")
        ).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 3), "Tasto Fine della tastiera non trovato")
        done.tap()
    }

    private func scrollFormToTop() {
        let marker = app.buttons["Uscita"]
        let scroll = verticalFormScrollView()
        for _ in 0..<8 {
            if marker.isHittable && marker.frame.minY >= 100 && marker.frame.minY <= 220 { return }
            dragForm(scroll, towardTop: true)
        }
        XCTAssertTrue(marker.isHittable, "L'inizio del form non è visibile")
    }

    private func scrollSplitPanelIntoView() {
        let marker = app.buttons["split_type_split"]
        let scroll = verticalFormScrollView()
        for _ in 0..<8 {
            if marker.isHittable && marker.frame.minY >= 100 && marker.frame.minY <= 240 { return }
            dragForm(scroll, towardTop: true)
        }
        XCTAssertTrue(marker.isHittable, "Il pannello divisione non è visibile")
    }

    private func dragForm(_ scroll: XCUIElement, towardTop: Bool) {
        let startY: CGFloat = towardTop ? 0.35 : 0.65
        let endY: CGFloat = towardTop ? 0.55 : 0.45
        let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startY))
        let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: endY))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    private func verticalFormScrollView() -> XCUIElement {
        let scroll = app.scrollViews["transaction_form_scroll"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 5), "ScrollView del form non trovato")
        return scroll
    }

    private func launchAppearance(_ appearance: String) {
        app.terminate()
        app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-uiuserinterfacestyle", appearance]
        app.launch()
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
