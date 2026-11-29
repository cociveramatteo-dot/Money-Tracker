import XCTest

@MainActor
final class SplitFormRegressionUITests: MoneyTrackerUITestCase {

    func testEqualSharesRecalculateAboveOneThousandWhenParticipantCountChanges() {
        openSplitForm(amount: "1200", name: uniqueName("SplitMigliaia"))

        let count = app.staticTexts["split_people_count"]
        let share = app.textFields["tf_split_owed_0"]
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        XCTAssertEqual(count.label, "3")
        XCTAssertEqual(share.value as? String, "400,00")

        app.buttons["split_people_increment"].tap()
        XCTAssertEqual(count.label, "4")
        XCTAssertEqual(share.value as? String, "300,00")

        app.buttons["split_people_decrement"].tap()
        XCTAssertEqual(count.label, "3")
        XCTAssertEqual(share.value as? String, "400,00")
    }

    func testSplitFormScreenshotsCaptureThePanelAndErrorStates() {
        openSplitForm(amount: "80", name: "Cena pizzeria")
        fillParticipantName(0, with: "Marco")
        fillParticipantName(1, with: "Anna")
        dismissKeyboard()
        bringParticipantFieldsIntoView()
        attachScreenshot("01-form-pari")

        setTextField("tf_split_quota", to: "30")
        dismissKeyboard()
        setTextField("tf_split_owed_1", to: "25")
        dismissKeyboard()
        bringParticipantFieldsIntoView()
        attachScreenshot("02-form-personalizzata")

        setTextField("tf_split_owed_0", to: "46")
        setTextField("tf_split_owed_1", to: "40")
        fillParticipantName(1, with: "Marco")
        app.buttons["split_people_increment"].tap()
        setTextField("tf_split_owed_2", to: "-1")
        dismissKeyboard()
        bringParticipantFieldsIntoView()
        XCTAssertTrue(app.descendants(matching: .any)["split_duplicate_warning"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["split_validation_error"].exists)
        attachScreenshot("03-form-errori")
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
        if done.exists { done.tap() }
    }

    private func bringParticipantFieldsIntoView() {
        let scroll = app.scrollViews["transaction_form_scroll"]
        let field = app.textFields["tf_split_owed_0"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        for _ in 0..<8 {
            if field.isHittable, field.frame.minY >= 180, field.frame.minY <= 430 { return }
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62))
            let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.38))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        XCTAssertTrue(field.isHittable, "Il pannello divisione non è visibile")
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
