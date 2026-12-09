import XCTest

final class BankAccountCatalogUITests: XCTestCase {
    @MainActor
    func testVerifiedCardLocksDraftAndLinksBackToAccountSettings() throws {
        throw XCTSkip("ARCHIVIATO S-93a (2026-12-09): catalogo notifiche bancarie generiche spento con BankFeatureFlags.genericNotificationsEnabled = false per il lancio 1.0")
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting", "--uitesting-bank-connection", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"]
        app.launch()
        let settings = app.buttons["Impostazioni"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        let bank = app.buttons["btn_siriBankAutomation"].firstMatch
        for _ in 0..<8 where !bank.isHittable { app.scrollViews.firstMatch.swipeUp() }
        XCTAssertTrue(bank.isHittable)
        bank.tap()

        // S-83c: le associazioni si modificano solo con «Ricevi bozze» acceso.
        let reception = app.switches["bank_notif_enable_toggle"].firstMatch
        XCTAssertTrue(reception.waitForExistence(timeout: 6))
        if (reception.value as? String) != "1" {
            let control = reception.switches.firstMatch
            (control.exists ? control : reception).tap()
        }
        let on = expectation(for: NSPredicate(format: "value == '1'"), evaluatedWith: reception)
        wait(for: [on], timeout: 5)

        let catalog = app.buttons["btn_bankAccounts"]
        XCTAssertTrue(catalog.waitForExistence(timeout: 6))
        catalog.tap()
        let entries = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "bank_link_account_"))
        let account = entries.matching(NSPredicate(format: "label CONTAINS[c] %@", "Conto Corrente")).firstMatch
        XCTAssertTrue(account.waitForExistence(timeout: 6))
        XCTAssertFalse(entries.matching(NSPredicate(format: "label CONTAINS[c] %@", "Contanti")).firstMatch.exists)
        let accountTitle = account.label
        XCTAssertTrue(accountTitle.contains("Conto Corrente"))
        account.tap()
        let connection = app.switches["toggle_accountBankNotif"].firstMatch
        XCTAssertTrue(connection.waitForExistence(timeout: 6))
        if (connection.value as? String) != "1" {
            let switchControl = connection.switches.firstMatch
            if switchControl.exists {
                switchControl.tap()
            } else {
                connection.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            }
            let connected = expectation(for: NSPredicate(format: "value == '1'"), evaluatedWith: connection)
            wait(for: [connected], timeout: 5)
            let bankPicker = app.descendants(matching: .any)["bank_connection_bank"]
            XCTAssertTrue(bankPicker.waitForExistence(timeout: 5))
            bankPicker.tap()
            app.buttons["UniCredit"].firstMatch.tap()
            let bankSelected = expectation(for: NSPredicate(format: "label CONTAINS[c] 'UniCredit'"), evaluatedWith: bankPicker)
            wait(for: [bankSelected], timeout: 5)
        }
        let add = app.buttons["bank_accounts_add"]
        XCTAssertTrue(add.waitForExistence(timeout: 6))
        add.tap()
        let source = app.textFields["bank_accounts_source"]
        XCTAssertTrue(source.waitForExistence(timeout: 6))
        source.tap()
        if (source.value as? String) != "unicredit" { source.typeText("unicredit") }
        let suffix = app.textFields["bank_accounts_suffix"]
        suffix.tap()
        suffix.typeText("2813")
        let save = app.buttons["bank_accounts_save"]
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 6))

        let nav = app.navigationBars["Conto Corrente"]
        XCTAssertTrue(nav.waitForExistence(timeout: 6))
        nav.buttons.firstMatch.tap()
        app.buttons["btn_bankAccounts_close"].tap()
        let inbox = app.buttons["btn_bankOpenInbox"]
        XCTAssertTrue(inbox.waitForExistence(timeout: 6))
        inbox.tap()
        let simulate = app.buttons["bank_btn_simulate"].firstMatch
        XCTAssertTrue(simulate.waitForExistence(timeout: 6))
        simulate.tap()
        let edit = app.buttons["Modifica"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 6))
        edit.tap()

        let locked = app.descendants(matching: .any)["bank_draft_account_locked"].firstMatch
        XCTAssertTrue(locked.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["bank_draft_account"].exists)
        XCTAssertLessThan(locked.frame.height, 85, "La riga del conto occupa troppo spazio nel pagamento")

        let payment = XCTAttachment(screenshot: app.screenshot())
        payment.name = "bozza-pagamento-conto-bloccato"
        payment.lifetime = .keepAlways
        self.add(payment)

        let transferToggle = app.switches["bank_draft_own_transfer"].firstMatch
        for _ in 0..<4 where !transferToggle.isHittable { app.swipeDown() }
        guard transferToggle.isHittable else { return XCTFail("Selettore giroconto non raggiungibile") }
        func tapTransferToggle() {
            // In a SwiftUI Form, the switch's accessibility frame includes its label.
            let control = CGVector(dx: 0.84, dy: (transferToggle.frame.midY - app.frame.minY) / app.frame.height)
            app.coordinate(withNormalizedOffset: control).tap()
        }
        tapTransferToggle()
        let from = app.descendants(matching: .any)["bank_draft_transfer_from_locked"].firstMatch
        guard from.waitForExistence(timeout: 6) else { return XCTFail("Conto di origine verificato assente nel giroconto") }
        XCTAssertLessThan(from.frame.height, 85, "La riga del conto occupa troppo spazio nel giroconto")
        let destination = app.buttons["bank_draft_transfer_to"].firstMatch
        XCTAssertTrue(destination.exists)
        XCTAssertLessThan(destination.frame.minY - from.frame.maxY, 20)

        let transfer = XCTAttachment(screenshot: app.screenshot())
        transfer.name = "bozza-giroconto-conto-bloccato"
        transfer.lifetime = .keepAlways
        self.add(transfer)

        tapTransferToggle()
        XCTAssertTrue(locked.waitForExistence(timeout: 6))

        let manage = app.buttons["bank_draft_manage_accounts"]
        let editor = app.collectionViews.containing(.any, identifier: "bank_draft_account_locked").firstMatch
        for _ in 0..<5 where !manage.isHittable {
            if editor.isHittable { editor.swipeUp() } else { app.swipeUp() }
        }
        guard manage.isHittable else { return XCTFail("Gestisci associazione non raggiungibile nell’editor") }
        XCTAssertLessThan(manage.frame.minY - locked.frame.maxY, 125)
        manage.tap()
        XCTAssertTrue(app.buttons["bank_accounts_add"].waitForExistence(timeout: 6))
    }
}
