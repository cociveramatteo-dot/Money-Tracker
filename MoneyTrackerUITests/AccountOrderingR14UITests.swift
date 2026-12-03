import XCTest

final class AccountOrderingR14UITests: MoneyTrackerUITestCase {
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
    func testAccountOrderingAndSeparatedCategoriesLightIT() throws {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }
        launch(language: "it", locale: "it", size: "UICTContentSizeCategoryL", dark: false)

        // 1) Home -> Gestisci / Ordina conti in Home con modalità di ordinamento + pallini colorati
        let homeOrderBtn = app.buttons["btn_homeAccountOrder"].firstMatch
        XCTAssertTrue(homeOrderBtn.waitForExistence(timeout: 5))
        homeOrderBtn.tap()
        let balance = app.buttons["homeSort_balance"].firstMatch
        let name = app.buttons["homeSort_name"].firstMatch
        XCTAssertTrue(balance.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["homeSort_custom"].exists)
        XCTAssertFalse(app.buttons["homeSort_balance_asc"].exists)
        XCTAssertFalse(app.buttons["homeSort_name_desc"].exists)
        balance.tap()
        XCTAssertEqual(balance.value as? String, "Ordine decrescente")
        balance.tap()
        XCTAssertEqual(balance.value as? String, "Ordine crescente")
        saveShot("r26-home-balance-it-light")
        name.tap()
        XCTAssertEqual(name.label, "Nome A–Z")
        name.tap()
        XCTAssertEqual(name.label, "Nome Z–A")
        saveShot("r26-home-name-it-light")
        app.buttons["btn_doneHomeAccounts"].firstMatch.tap()

        homeOrderBtn.tap()
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.label, "Nome Z–A")
        app.buttons["btn_doneHomeAccounts"].firstMatch.tap()

        // 2) Tab Conti -> verifica separazione Liquidità / Risparmi (nessun "Risparmio e investimenti")
        goToTab("Conti")
        XCTAssertTrue(app.descendants(matching: .any)["accountGroupHeader_liquidity"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["accountGroupHeader_savings"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Risparmio e investimenti"].exists, "La vecchia categoria unificata non deve più esistere")
        saveShot("r14-conti-separated-it-light")

        // 3) Apri «Ordina conti»: modalità Per categoria
        let orderBtn = app.buttons["btn_accountsOrder"].firstMatch
        XCTAssertTrue(orderBtn.waitForExistence(timeout: 5), "Pulsante Ordina conti non trovato in Conti")
        orderBtn.tap()

        let byCat = app.buttons["orderMode_byCategory"].firstMatch
        XCTAssertTrue(byCat.waitForExistence(timeout: 5))
        let moveSavUp = app.buttons["btn_moveCatUp_savings"].firstMatch
        XCTAssertTrue(moveSavUp.waitForExistence(timeout: 5), "Tasto sposta categoria Risparmi su non trovato")
        moveSavUp.tap()
        saveShot("r14-conti-order-cat-it-light")

        // 4) Passa a modalità Senza categorie e tocca Importo (freccia 360°)
        let flatMode = app.buttons["orderMode_flat"].firstMatch
        XCTAssertTrue(flatMode.waitForExistence(timeout: 5))
        flatMode.tap()
        let flatAmount = app.buttons["btn_flatSortAmount"].firstMatch
        XCTAssertTrue(flatAmount.waitForExistence(timeout: 5))
        flatAmount.tap()
        saveShot("r14-conti-order-flat-it-light")

        // 5) Salva e verifica che i conti compaiano senza intestazioni di categoria
        app.buttons["btn_saveAccountsOrder"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'accountRow_'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["accountGroupHeader_liquidity"].exists, "In modalità Senza categorie le intestazioni categoria devono sparire")
    }

    @MainActor
    func testAccountOrderingDarkGermanXL() throws {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }
        launch(language: "de", locale: "de_DE", size: "UICTContentSizeCategoryAccessibilityLarge", dark: true)

        let order = app.buttons["btn_homeAccountOrder"].firstMatch
        XCTAssertTrue(order.waitForExistence(timeout: 8))
        for _ in 0..<4 where !order.isHittable { app.swipeUp() }
        order.tap()
        XCTAssertTrue(app.buttons["homeSort_custom"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["homeSort_balance"].firstMatch.isHittable)
        XCTAssertTrue(app.buttons["homeSort_name"].firstMatch.isHittable)
        saveShot("r26-home-de-dark-xl")
        app.buttons["btn_doneHomeAccounts"].firstMatch.tap()

        goToTab("Conti")
        XCTAssertTrue(app.descendants(matching: .any)["accountGroupHeader_liquidity"].waitForExistence(timeout: 5))
        saveShot("r14-conti-de-dark-xl")

        app.buttons["btn_accountsOrder"].firstMatch.tap()
        XCTAssertTrue(app.buttons["orderMode_byCategory"].waitForExistence(timeout: 5))
        saveShot("r14-conti-order-de-dark-xl")
    }
}
