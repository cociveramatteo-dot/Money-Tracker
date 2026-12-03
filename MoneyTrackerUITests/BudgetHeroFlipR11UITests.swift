import XCTest

final class BudgetHeroFlipR11UITests: MoneyTrackerUITestCase {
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
    func testBudgetHeroFlipLightIT() throws {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }
        launch(language: "it", locale: "it", size: "UICTContentSizeCategoryL", dark: false)

        goToTab("Pianifica")

        let title = app.staticTexts["budget_heroTitle"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "Titolo hero budget non trovato")
        XCTAssertEqual(title.label, "Budget categorie")
        let sideAAmount = app.staticTexts["budget_heroAmount"].firstMatch.label
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'budgetRow_'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        saveShot("r11-side-a-it-light")

        // Flip 180° su asse orizzontale verso Budget conti
        let flipBtn = app.buttons["btn_budgetHeroFlip"].firstMatch
        XCTAssertTrue(flipBtn.waitForExistence(timeout: 5), "Tasto flip hero budget non trovato")
        flipBtn.tap()

        XCTAssertTrue(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Budget conti"), object: title)], timeout: 5) == .completed,
            "Dopo il flip deve comparire 'Budget conti', trovato: \(title.label)"
        )
        let sideBAmount = app.staticTexts["budget_heroAmount"].firstMatch.label
        XCTAssertNotEqual(sideAAmount, sideBAmount, "Budget conti e Budget categorie devono essere separati")
        XCTAssertFalse(rows.firstMatch.exists, "Il lato conti non deve mostrare i budget per categoria")
        XCTAssertTrue(app.descendants(matching: .any)["budget_list_empty"].exists)
        saveShot("r11-side-b-it-light")

        // Flip ritorno a Budget categorie
        flipBtn.tap()
        XCTAssertTrue(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Budget categorie"), object: title)], timeout: 5) == .completed
        )
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testBudgetHeroFlipDarkGermanXL() throws {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }
        launch(language: "de", locale: "de_DE", size: "UICTContentSizeCategoryAccessibilityLarge", dark: true)

        goToTab("Pianifica")

        let title = app.staticTexts["budget_heroTitle"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Kategorie-Budgets")
        saveShot("r11-side-a-de-dark-xl")

        let flipBtn = app.buttons["btn_budgetHeroFlip"].firstMatch
        XCTAssertTrue(flipBtn.waitForExistence(timeout: 5))
        flipBtn.tap()

        XCTAssertTrue(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Konto-Budgets"), object: title)], timeout: 5) == .completed
        )
        saveShot("r11-side-b-de-dark-xl")
    }
}
