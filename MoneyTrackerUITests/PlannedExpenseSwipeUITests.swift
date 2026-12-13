import XCTest

final class PlannedExpenseSwipeUITests: MoneyTrackerUITestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testFixedExpenseSwipeItalianLight() {
        checkFixedExpenseSwipe(language: "it", appearance: .light, largeText: false)
    }

    @MainActor
    func testFixedExpenseSwipeGermanDarkAccessibilityXL() {
        checkFixedExpenseSwipe(language: "de", appearance: .dark, largeText: true)
    }

    @MainActor
    private func checkFixedExpenseSwipe(language: String, appearance: XCUIDevice.Appearance, largeText: Bool) {
        let previous = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = previous }
        XCUIDevice.shared.appearance = appearance
        app = XCUIApplication()
        let size = largeText ? "UICTContentSizeCategoryAccessibilityXL" : "UICTContentSizeCategoryL"
        app.launchArguments = ["--uitesting", "-AppleLanguages", "(\(language))", "-AppleLocale", language,
                               "-UIPreferredContentSizeCategoryName", size]
        app.launch()

        let name = uniqueName("ST01")
        goToTab("Movimenti")
        openTransactionsSection("Fisse")
        tapFAB(menuItem: "fabMenu_addTransaction")
        enterTransactionField("tf_amount", text: "19")
        enterTransactionField("tf_name", text: name)
        let fixed = app.switches["toggle_isFixed"]
        for _ in 0..<12 where !fixed.isHittable {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.36))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.16)))
        }
        XCTAssertTrue(fixed.isHittable)
        let done = app.switches["toggle_isDone"]
        for _ in 0..<3 where (fixed.value as? String) != "1" {
            fixed.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            if done.waitForExistence(timeout: 2) { break }
        }
        XCTAssertTrue(done.exists)
        XCTAssertEqual(done.value as? String, "0")
        saveTransactionForm()

        let plannedValue = language == "de" ? "Geplant" : "Pianificato"
        let doneValue = language == "de" ? "Erledigt" : "Fatto"
        let confirmLabel = language == "de" ? "Bestätigen" : "Conferma"
        for (initial, action, result) in [(plannedValue, confirmLabel, doneValue), (doneValue, plannedValue, plannedValue)] {
            let row = scrollToSwipeableRow(named: name)
            XCTAssertTrue(row.isHittable)
            XCTAssertEqual(row.value as? String, initial)
            let button = app.buttons[action]
            for _ in 0..<3 {
                let before = row.coordinate(withNormalizedOffset: CGVector(dx: 0.23, dy: 0.5))
                let after = row.coordinate(withNormalizedOffset: CGVector(dx: 0.64, dy: 0.5))
                before.press(forDuration: 0.05, thenDragTo: after)
                if button.waitForExistence(timeout: 3) { break }
            }
            XCTAssertTrue(button.exists)
            button.tap()
            let movedRow = scrollToTransactionRow(named: name)
            let expected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", result), object: movedRow)
            XCTAssertEqual(XCTWaiter.wait(for: [expected], timeout: 5), .completed)
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = "st01-ios-\(language)-\(result)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    /// Porta la riga tutta dentro la parte visibile della lista (sotto i filtri, sopra la barra) prima dello
    /// swipe orizzontale. Si trascina solo quanto manca e senza inerzia: col testo molto grande la lista
    /// è bassa e uno scorrimento intero la lancerebbe sotto l'intestazione.
    @MainActor
    private func scrollToSwipeableRow(named name: String) -> XCUIElement {
        let row = scrollToTransactionRow(named: name)
        let list = app.collectionViews.firstMatch
        let tabBarTop = app.buttons["tab_movimenti"].frame.minY
        let safeTop = list.exists ? list.frame.minY : app.frame.height * 0.45
        let safeBottom = min(tabBarTop, list.exists ? list.frame.maxY : tabBarTop) - 16
        let middle = (safeTop + safeBottom) / 2
        for _ in 0..<8 where row.exists && (row.frame.minY < safeTop || row.frame.maxY > safeBottom) {
            let limit = (safeBottom - safeTop) / 2
            let delta = max(-limit, min(limit, row.frame.midY - middle))
            let start = app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: app.frame.midX, dy: middle + delta / 2))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -delta)),
                        withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        return row
    }
}
