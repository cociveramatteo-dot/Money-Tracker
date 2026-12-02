import XCTest

@MainActor
final class SortMenuUITests: MoneyTrackerUITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSortMenusAcrossHomeMovementsBudgetAndGoals() {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }
        XCUIDevice.shared.appearance = .light

        app = XCUIApplication()
        app.launchArguments = ["--uitesting"]
        app.launch()

        // 1. Home → Ultimi movimenti sort menu
        let homeSort = app.buttons["btn_homeRecentSort"]
        for _ in 0..<8 where !homeSort.isHittable { app.swipeUp() }
        XCTAssertTrue(homeSort.waitForExistence(timeout: 6), "Menu ordinamento Home non trovato")
        homeSort.tap()
        let importoOpt = app.buttons["Importo"]
        XCTAssertTrue(importoOpt.waitForExistence(timeout: 4), "Opzione Importo non trovata nel menu")
        importoOpt.tap()

        let homeShot = XCTAttachment(screenshot: app.screenshot())
        homeShot.name = "r08-home-sort-light"
        homeShot.lifetime = .keepAlways
        add(homeShot)

        // 2. Movimenti → chip sort menu (stesso stile di Mese)
        goToTab("Movimenti")
        let txSort = app.buttons["btn_txSort"]
        XCTAssertTrue(txSort.waitForExistence(timeout: 6), "Menu ordinamento Movimenti non trovato")
        txSort.tap()
        let nameOpt = app.buttons["Nome"]
        XCTAssertTrue(nameOpt.waitForExistence(timeout: 4), "Opzione Nome non trovata nel menu Movimenti")
        nameOpt.tap()

        let txShot = XCTAttachment(screenshot: app.screenshot())
        txShot.name = "r08-movements-sort-light"
        txShot.lifetime = .keepAlways
        add(txShot)

        // 3. Pianifica → Budget + Obiettivi sort menus
        goToTab("Pianifica")
        let budgetSort = app.buttons["btn_budgetSort"]
        XCTAssertTrue(budgetSort.waitForExistence(timeout: 6), "Menu ordinamento Budget non trovato")

        let budgetShot = XCTAttachment(screenshot: app.screenshot())
        budgetShot.name = "r08-budget-sort-light"
        budgetShot.lifetime = .keepAlways
        add(budgetShot)

        let goalsSeg = app.buttons["planning_goals"]
        XCTAssertTrue(goalsSeg.waitForExistence(timeout: 5))
        goalsSeg.tap()
        let goalSort = app.buttons["btn_goalSort"]
        XCTAssertTrue(goalSort.waitForExistence(timeout: 6), "Menu ordinamento Obiettivi non trovato")

        let goalShot = XCTAttachment(screenshot: app.screenshot())
        goalShot.name = "r08-goals-sort-light"
        goalShot.lifetime = .keepAlways
        add(goalShot)
    }

    func testSortMenuDarkGermanAXXL() {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }
        XCUIDevice.shared.appearance = .dark

        app = XCUIApplication()
        app.launchArguments = [
            "--uitesting",
            "-AppleLanguages", "(de)",
            "-AppleLocale", "de_DE",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL",
        ]
        app.launch()

        let movTab = app.buttons["tab_movimenti"]
        XCTAssertTrue(movTab.waitForExistence(timeout: 8))
        movTab.tap()

        let txSort = app.buttons["btn_txSort"]
        XCTAssertTrue(txSort.waitForExistence(timeout: 6), "Sort button missing in Movimenti DE AX-XL")

        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "r08-movements-sort-de-axxl-dark"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
