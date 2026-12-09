import XCTest

final class BankNotificationConnectionUITests: MoneyTrackerUITestCase {
    override func setUpWithError() throws {
        throw XCTSkip("ARCHIVIATO S-93a (2026-12-09): flusso notifiche bancarie generiche spento con BankFeatureFlags.genericNotificationsEnabled = false per il lancio 1.0")
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--uitesting", "--uitesting-bank-connection", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"]
    }

    @MainActor
    func testAccountsAndCatalogShareConnectionAndReceptionSwitch() {
        app.launch()
        goToTab("Conti")
        openAccount()
        let toggle = app.switches["toggle_accountBankNotif"].firstMatch
        reveal(toggle)
        XCTAssertFalse(toggle.isEnabled)
        XCTAssertEqual(toggle.value as? String, "0")
        reveal(app.buttons["bank_connection_open_reception"])
        capture("s83c-ios-ricezione-bloccata")
        reveal(app.buttons["btn_saveAccount"])
        app.buttons["btn_saveAccount"].tap()
        XCTAssertTrue(app.textFields["tf_accountName"].waitForNonExistence(timeout: 8))

        openAccount()
        let receptionLink = app.buttons["bank_connection_open_reception"]
        reveal(receptionLink)
        receptionLink.tap()
        let global = app.switches["bank_notif_enable_toggle"].firstMatch
        XCTAssertTrue(global.waitForExistence(timeout: 5))
        XCTAssertEqual(global.value as? String, "0")
        setSwitch(global, on: true)
        app.buttons["Chiudi"].firstMatch.tap()

        reveal(toggle)
        XCTAssertTrue(toggle.isEnabled)
        showStatus("Spento", capture: "s83c-ios-spento")
        setSwitch(toggle, on: true)
        choose("Fineco")
        showStatus("In attesa", capture: "s83c-ios-in-attesa")
        reveal(app.buttons["btn_saveAccount"])
        app.buttons["btn_saveAccount"].tap()
        XCTAssertTrue(app.textFields["tf_accountName"].waitForNonExistence(timeout: 8))

        openAccount()
        showStatus("In attesa")
        let manage = app.buttons["bank_connection_manage"]
        reveal(manage)
        manage.tap()
        showStatus("In attesa")
        choose("UniCredit", inCatalog: true)
        showStatus("Collegato")
        app.buttons["btn_bankAccounts_close"].firstMatch.tap()
        showStatus("Collegato", capture: "s83c-ios-collegato")
        app.buttons["btn_cancelAddAccount"].tap()

        openAccount()
        reveal(toggle)
        setSwitch(toggle, on: false)
        showStatus("Spento")
        reveal(app.buttons["btn_saveAccount"])
        app.buttons["btn_saveAccount"].tap()
        XCTAssertTrue(app.textFields["tf_accountName"].waitForNonExistence(timeout: 8))
        openAccount()
        reveal(manage)
        manage.tap()
        showStatus("Spento")
    }

    @MainActor
    func testDraftAssociationAndDisabledEditor() {
        app.launch()
        goToTab("Conti")
        openAccount()
        let reception = app.buttons["bank_connection_open_reception"]
        reveal(reception)
        reception.tap()
        let global = app.switches["bank_notif_enable_toggle"].firstMatch
        XCTAssertTrue(global.waitForExistence(timeout: 5))
        setSwitch(global, on: true)
        app.buttons["Chiudi"].firstMatch.tap()

        let toggle = app.switches["toggle_accountBankNotif"].firstMatch
        reveal(toggle)
        setSwitch(toggle, on: true)
        choose("Fineco")
        let manage = app.buttons["bank_connection_manage"]
        reveal(manage)
        manage.tap()
        let add = app.buttons["bank_accounts_add"].firstMatch
        reveal(add)
        add.tap()
        let suffix = app.textFields["bank_accounts_suffix"].firstMatch
        reveal(suffix)
        suffix.tap()
        suffix.typeText("2813")
        let saveLink = app.buttons["bank_accounts_save"].firstMatch
        if !saveLink.isEnabled { capture("s83c-ios-editor-prima-del-salvataggio") }
        XCTAssertEqual(app.textFields["bank_accounts_source"].firstMatch.value as? String, "fineco")
        XCTAssertEqual(suffix.value as? String, "2813")
        XCTAssertTrue(saveLink.isEnabled)
        saveLink.tap()
        let verified = app.staticTexts["Verificato"].firstMatch
        XCTAssertTrue(verified.waitForExistence(timeout: 5))
        capture("s83c-ios-associazione-in-bozza")
        app.buttons["btn_bankAccounts_close"].firstMatch.tap()
        let saveAccount = app.buttons["btn_saveAccount"]
        reveal(saveAccount)
        saveAccount.tap()
        XCTAssertTrue(app.textFields["tf_accountName"].waitForNonExistence(timeout: 8))

        openAccount()
        reveal(toggle)
        setSwitch(toggle, on: false)
        reveal(saveAccount)
        saveAccount.tap()
        XCTAssertTrue(app.textFields["tf_accountName"].waitForNonExistence(timeout: 8))

        openAccount()
        reveal(manage)
        manage.tap()
        XCTAssertTrue(app.staticTexts["Disattivato"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(verified.exists)
        let rule = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bank_account_link_'")).firstMatch
        reveal(rule)
        rule.tap()
        let blocked = app.switches["bank_accounts_link_enabled"].firstMatch
        reveal(blocked)
        XCTAssertFalse(blocked.isEnabled)
        XCTAssertEqual(blocked.value as? String, "0")
        XCTAssertFalse(saveLink.isEnabled)
        let back = app.buttons["bank_accounts_back_to_connection"].firstMatch
        reveal(back)
        capture("s83c-ios-associazione-bloccata")
        back.tap()
        XCTAssertTrue(blocked.waitForNonExistence(timeout: 5))
        let catalog = app.scrollViews.containing(.button, identifier: "bank_accounts_add").firstMatch
        let catalogToggle = catalog.switches["toggle_accountBankNotif"].firstMatch
        for _ in 0..<4 where !catalogToggle.isHittable { catalog.swipeDown() }
        XCTAssertTrue(catalogToggle.isHittable)
        setSwitch(catalogToggle, on: true)
        XCTAssertTrue(verified.waitForExistence(timeout: 5))
    }

    @MainActor private func openAccount(named name: String = "Conto Corrente") {
        let row = app.descendants(matching: .any)["accountRow_\(name)"].firstMatch
        let tab = app.buttons["tab_conti"]
        for _ in 0..<6 where !row.isHittable || row.frame.midY >= tab.frame.minY - 10 {
            app.swipeUp()
        }
        XCTAssertTrue(row.isHittable)
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5)).tap()
        XCTAssertTrue(app.textFields["tf_accountName"].waitForExistence(timeout: 7))
    }

    @MainActor private func choose(_ bank: String, inCatalog: Bool = false) {
        let menus = app.descendants(matching: .any).matching(identifier: "bank_connection_bank")
        let menu: XCUIElement
        if inCatalog {
            let navigation = app.navigationBars["Conto Corrente"]
            XCTAssertTrue(navigation.waitForExistence(timeout: 5))
            // The account form beneath the catalog sheet exposes its own selector.
            let visible = menus.allElementsBoundByIndex.filter { !$0.frame.isEmpty && $0.frame.minY >= navigation.frame.maxY }
            guard let first = visible.min(by: { $0.frame.minY < $1.frame.minY }) else {
                return XCTFail("Selettore della banca assente nel catalogo")
            }
            menu = first
            menu.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        } else {
            menu = menus.firstMatch
            reveal(menu)
            menu.tap()
        }
        let option = app.buttons[bank].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        option.tap()
    }

    @MainActor private func reveal(_ element: XCUIElement) {
        for _ in 0..<7 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable, "Elemento non visibile: \(element)")
    }

    @MainActor private func setSwitch(_ element: XCUIElement, on: Bool) {
        let expected = on ? "1" : "0"
        let frame = element.frame
        for offset in [max(0.5, 1 - 22 / frame.width), 0.85, 0.5] {
            if element.value as? String == expected { return }
            element.coordinate(withNormalizedOffset: CGVector(dx: offset, dy: 0.5)).tap()
            let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", expected), object: element)
            if XCTWaiter.wait(for: [changed], timeout: 2) == .completed { return }
        }
        XCTAssertEqual(element.value as? String, expected)
    }

    @MainActor private func showStatus(_ label: String, capture name: String? = nil) {
        let status = app.staticTexts.matching(NSPredicate(format: "label == %@", label)).firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 5), "Stato atteso: \(label)")
        if let name {
            reveal(app.switches["toggle_accountBankNotif"].firstMatch)
            capture(name)
        }
    }

    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
