import XCTest

final class BankNotificationConnectionUITests: MoneyTrackerUITestCase {
    override func setUpWithError() throws {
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
        openAccount()
        reveal(manage)
        manage.tap()
        showStatus("Spento")
    }

    @MainActor private func openAccount() {
        let row = app.staticTexts["Conto Corrente"].firstMatch
        reveal(row)
        row.tap()
        let editName = app.textFields["tf_accountName"]
        if !editName.waitForExistence(timeout: 4) {
            row.press(forDuration: 0.7)
            let edit = app.buttons["account_edit"].firstMatch
            XCTAssertTrue(edit.waitForExistence(timeout: 5))
            edit.tap()
        }
        XCTAssertTrue(editName.waitForExistence(timeout: 7))
    }

    @MainActor private func choose(_ bank: String, inCatalog: Bool = false) {
        let menus = app.buttons.matching(identifier: "bank_connection_bank")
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
