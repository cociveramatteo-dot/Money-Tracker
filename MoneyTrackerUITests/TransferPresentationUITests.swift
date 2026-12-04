import XCTest

final class TransferPresentationUITests: MoneyTrackerUITestCase {
    @MainActor
    func testNamedTransferShowsOneUnsignedRowAndReopensTheTransferEditor() {
        let title = "Fondo viaggio"
        goToTab("Movimenti")
        clearTransactionFilters()
        openTransactionsSection("Trasf.")
        tapFAB(menuItem: "fabMenu_addTransfer")

        let nameField = app.textFields["tf_transferTitle"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 8))
        nameField.tap()
        nameField.typeText(title)
        let amount = app.textFields["tf_transferAmount"]
        amount.tap()
        amount.typeText("37")

        let save = app.buttons["btn_saveTransfer"]
        let form = app.scrollViews.firstMatch
        for _ in 0..<7 where !save.isHittable { form.swipeUp() }
        XCTAssertTrue(save.isHittable)
        save.tap()

        XCTAssertTrue(save.waitForNonExistence(timeout: 8))
        let rows = app.staticTexts.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", title, title + ","))
        let row = scrollToTransactionRow(named: title)
        XCTAssertTrue(row.exists)
        // SwiftUI can expose multiple accessibility elements for the same List row.
        let rowIDs = Set(rows.allElementsBoundByIndex.map { $0.identifier }.filter { $0.hasPrefix("txRow_") })
        XCTAssertEqual(rowIDs, [row.identifier])
        XCTAssertTrue(row.label.contains("→"))
        XCTAssertTrue(row.label.contains("37"))
        XCTAssertFalse(row.label.contains("+37"))
        XCTAssertFalse(row.label.contains("−37"))
        XCTAssertFalse(row.label.contains("Giroconto"))

        row.tap()
        XCTAssertTrue(nameField.waitForExistence(timeout: 8))
        XCTAssertEqual(nameField.value as? String, title)
        let editor = app.scrollViews.containing(.textField, identifier: "tf_transferTitle").firstMatch
        XCTAssertTrue(editor.exists)
        XCTAssertFalse(editor.staticTexts["Categoria"].exists)
    }
}
