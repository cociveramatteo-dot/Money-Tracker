import XCTest

final class SiriAccountNotifR13UITests: MoneyTrackerUITestCase {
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
    private func setSwitchOn(_ element: XCUIElement) {
        let width = element.frame.width
        for offset in [max(0.5, 1 - 22 / width), 0.85, 0.5] {
            if element.value as? String == "1" { return }
            element.coordinate(withNormalizedOffset: CGVector(dx: offset, dy: 0.5)).tap()
            let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: element)
            if XCTWaiter.wait(for: [changed], timeout: 2) == .completed { return }
        }
        XCTAssertEqual(element.value as? String, "1")
    }

    /// S-83c: i collegamenti si attivano solo con «Ricevi bozze» acceso.
    @MainActor
    private func enableBankReception() {
        app.buttons["btn_siriBankAutomation"].firstMatch.tap()
        let reception = app.switches["bank_notif_enable_toggle"].firstMatch
        XCTAssertTrue(reception.waitForExistence(timeout: 5))
        setSwitchOn(reception)
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
    }

    /// S-83c: la guida compare solo dopo aver scelto la banca (stato «In attesa»).
    @MainActor
    private func turnOnConnection(_ toggle: XCUIElement, in scroll: XCUIElement) {
        for _ in 0..<4 where !toggle.isHittable { scroll.swipeUp() }
        setSwitchOn(toggle)
        let bank = app.buttons["bank_connection_bank"].firstMatch
        XCTAssertTrue(bank.waitForExistence(timeout: 5), "Scelta della banca non visibile")
        for _ in 0..<4 where !bank.isHittable { scroll.swipeUp() }
        bank.tap()
        let fineco = app.buttons["Fineco"].firstMatch
        XCTAssertTrue(fineco.waitForExistence(timeout: 5))
        fineco.tap()
    }

    @MainActor
    @discardableResult
    private func openBankAccount(named name: String) -> XCUIElement {
        let row = app.descendants(matching: .any)["accountRow_\(name)"].firstMatch
        let tab = app.buttons["tab_conti"]
        for _ in 0..<6 where !row.isHittable || row.frame.midY >= tab.frame.minY - 10 {
            app.swipeUp()
        }
        XCTAssertTrue(row.isHittable)
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5)).tap()
        XCTAssertTrue(app.textFields["tf_accountName"].waitForExistence(timeout: 7))
        return row
    }

    @MainActor
    func testSiriSectionAndAccountBankNotifToggleIT() throws {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }
        launch(language: "it", locale: "it", size: "UICTContentSizeCategoryL", dark: false)

        // 1) Sezione Siri & Comandi rapidi in Impostazioni
        let settingsBtn = app.buttons["Impostazioni"].firstMatch
        XCTAssertTrue(settingsBtn.waitForExistence(timeout: 8))
        settingsBtn.tap()

        let scroll = app.scrollViews.firstMatch
        let bankAutoBtn = app.buttons["btn_siriBankAutomation"].firstMatch
        for _ in 0..<14 {
            if bankAutoBtn.exists && bankAutoBtn.isHittable { break }
            scroll.swipeUp()
        }
        XCTAssertTrue(bankAutoBtn.waitForExistence(timeout: 5), "Riga Notifiche bancarie automatiche non trovata in Siri")
        XCTAssertTrue(app.buttons["btn_siriOpenShortcuts"].firstMatch.exists, "Pulsante Apri Comandi rapidi non trovato")
        saveShot("r13-settings-siri-it-light")
        enableBankReception()

        app.buttons["btn_closeSettings"].firstMatch.tap()

        // 2) Conti -> Modifica conto -> toggle Collega il conto tramite notifiche espandibile
        goToTab("Conti")
        let account = openBankAccount(named: "Conto Corrente")

        let editScroll = app.scrollViews.firstMatch
        let toggle = app.switches["toggle_accountBankNotif"].firstMatch
        for _ in 0..<8 {
            if toggle.exists && toggle.isHittable { break }
            editScroll.swipeUp()
        }
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "Toggle Collega il conto tramite notifiche non trovato")
        turnOnConnection(toggle, in: editScroll)

        let activateBtn = app.buttons["btn_accountBankNotifActivate"].firstMatch
        for _ in 0..<3 {
            if activateBtn.exists && activateBtn.isHittable { break }
            editScroll.swipeUp()
        }
        XCTAssertTrue(activateBtn.waitForExistence(timeout: 5), "Card espansa con tasto Attiva non visibile")
        saveShot("r13-account-bank-notif-it-light")

        // Salva il conto e verifica che non ci siano errori
        let saveBtn = app.buttons["btn_saveAccount"].firstMatch
        for _ in 0..<3 {
            if saveBtn.exists && saveBtn.isHittable { break }
            editScroll.swipeUp()
        }
        XCTAssertTrue(saveBtn.waitForExistence(timeout: 5))
        saveBtn.tap()
        XCTAssertTrue(account.waitForExistence(timeout: 5))
    }

    @MainActor
    func testSiriAndAccountNotifDarkGermanXL() throws {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }
        launch(language: "de", locale: "de_DE", size: "UICTContentSizeCategoryAccessibilityLarge", dark: true)

        let settingsBtn = app.buttons["Einstellungen"].firstMatch
        XCTAssertTrue(settingsBtn.waitForExistence(timeout: 8))
        settingsBtn.tap()

        let scroll = app.scrollViews.firstMatch
        let bankAutoBtn = app.buttons["btn_siriBankAutomation"].firstMatch
        for _ in 0..<18 {
            if bankAutoBtn.exists && bankAutoBtn.isHittable { break }
            scroll.swipeUp()
        }
        XCTAssertTrue(bankAutoBtn.waitForExistence(timeout: 5))
        saveShot("r13-settings-siri-de-dark-xl")
        enableBankReception()

        app.buttons["btn_closeSettings"].firstMatch.tap()

        goToTab("Conti")
        openBankAccount(named: "Girokonto")

        let editScroll = app.scrollViews.firstMatch
        let toggle = app.switches["toggle_accountBankNotif"].firstMatch
        for _ in 0..<10 {
            if toggle.exists && toggle.isHittable { break }
            editScroll.swipeUp()
        }
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        turnOnConnection(toggle, in: editScroll)
        let activateBtn = app.buttons["btn_accountBankNotifActivate"].firstMatch
        for _ in 0..<4 {
            if activateBtn.exists && activateBtn.isHittable { break }
            editScroll.swipeUp()
        }
        XCTAssertTrue(activateBtn.waitForExistence(timeout: 5))
        saveShot("r13-account-bank-notif-de-dark-xl")
    }
}
