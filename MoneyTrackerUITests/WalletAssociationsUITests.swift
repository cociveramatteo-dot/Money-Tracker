import XCTest

/// S-93a: Verifica UI delle nuove schermate Wallet + ultime 4 cifre (Conti → Modifica → Gestisci associazioni,
/// Impostazioni → Automazioni → Pagamenti con il telefono, Conti collegati, Guida Wallet, assenza di «Cosa ha imparato»)
/// in tema chiaro e scuro, con catture PNG in `.cantiere/tmp/s93a-catture/`.
final class WalletAssociationsUITests: MoneyTrackerUITestCase {
    private let captureDir = URL(fileURLWithPath: "/Users/matteo/Desktop/APP/MoneyTracker/.cantiere/tmp/s93a-catture", isDirectory: true)

    override func setUpWithError() throws {
        continueAfterFailure = false
        try? FileManager.default.createDirectory(at: captureDir, withIntermediateDirectories: true)
    }

    @MainActor
    func testWalletFlowAndScreenshotsLightAndDark() {
        let previousAppearance = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = previousAppearance }

        for dark in [false, true] {
            XCUIDevice.shared.appearance = dark ? .dark : .light
            runFullFlow(theme: dark ? "dark" : "light")
        }
    }

    @MainActor
    private func runFullFlow(theme: String) {
        app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"]
        app.launch()
        defer { app.terminate() }

        // 1. Conti -> Modifica conto -> Interruttore Wallet + Gestisci associazioni (aggiungi, modifica, elimina)
        goToTab("Conti")
        let accountRow = app.staticTexts["Conto Corrente"].firstMatch
        XCTAssertTrue(accountRow.waitForExistence(timeout: 10), "Conto Corrente must exist")
        accountRow.tap()

        let nameField = app.textFields["tf_accountName"].firstMatch
        XCTAssertTrue(nameField.waitForExistence(timeout: 8), "Edit account sheet must open")

        // Verifica che il vecchio interruttore generico NON esista
        XCTAssertFalse(app.switches["toggle_accountBankNotif"].exists, "Generic bank toggle must not exist")

        let walletToggle = app.switches["toggle_accountWallet"].firstMatch
        reveal(walletToggle)
        XCTAssertTrue(walletToggle.waitForExistence(timeout: 5), "Wallet toggle must exist in edit account")
        if (walletToggle.value as? String) != "1" {
            walletToggle.tap()
        }

        let manageBtn = app.buttons["bank_connection_manage"].firstMatch
        reveal(manageBtn)
        XCTAssertTrue(manageBtn.waitForExistence(timeout: 5), "Gestisci associazioni row must appear when Wallet is ON")
        saveShot("01-conti-modifica-wallet-\(theme)")

        manageBtn.tap()
        let addDigitsBtn = app.buttons["btn_walletAddDigits"].firstMatch
        XCTAssertTrue(addDigitsBtn.waitForExistence(timeout: 6), "Aggiungi cifre button must exist")
        addDigitsBtn.tap()

        let digitsField = app.textFields["tf_walletDigitsInput"].firstMatch
        XCTAssertTrue(digitsField.waitForExistence(timeout: 5))
        digitsField.tap()
        digitsField.typeText("2813")
        app.buttons["btn_walletDigitsSave"].firstMatch.tap()

        XCTAssertTrue(app.otherElements["wallet_digits_row_2813"].waitForExistence(timeout: 5) ||
                      app.staticTexts["•••• 2813"].waitForExistence(timeout: 5), "2813 row must appear")
        saveShot("02-gestisci-associazioni-\(theme)")

        // Modifica 2813 -> 4455
        let editBtn = app.buttons["btn_walletEditDigits_2813"].firstMatch
        XCTAssertTrue(editBtn.waitForExistence(timeout: 5))
        editBtn.tap()
        let editField = app.textFields["tf_walletDigitsInput"].firstMatch
        XCTAssertTrue(editField.waitForExistence(timeout: 5))
        editField.tap()
        let clear = String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4)
        editField.typeText(clear + "4455")
        app.buttons["btn_walletDigitsSave"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["•••• 4455"].waitForExistence(timeout: 5), "4455 must replace 2813")

        app.buttons["btn_walletAssocClose"].firstMatch.tap()
        let saveBtn = app.buttons["btn_saveAccount"].firstMatch
        reveal(saveBtn)
        saveBtn.tap()
        XCTAssertTrue(nameField.waitForNonExistence(timeout: 8))

        // Regola (d) end-to-end: spegni Wallet -> salva -> riapri -> riaccendi -> cifre azzerate (solo in light per velocità)
        if theme == "light" {
            let accRow2 = app.staticTexts["Conto Corrente"].firstMatch
            XCTAssertTrue(accRow2.waitForExistence(timeout: 6))
            accRow2.tap()
            XCTAssertTrue(nameField.waitForExistence(timeout: 6))
            let wt = app.switches["toggle_accountWallet"].firstMatch
            reveal(wt)
            XCTAssertEqual(wt.value as? String, "1", "Wallet toggle must remain ON after saving 4455")
            wt.tap()
            reveal(saveBtn)
            saveBtn.tap()
            XCTAssertTrue(nameField.waitForNonExistence(timeout: 6))

            // Riapri e riaccendi: le cifre devono azzerarsi
            XCTAssertTrue(accRow2.waitForExistence(timeout: 6))
            accRow2.tap()
            XCTAssertTrue(nameField.waitForExistence(timeout: 6))
            reveal(wt)
            XCTAssertEqual(wt.value as? String, "0", "Wallet toggle must be OFF")
            wt.tap()
            let manageBtn2 = app.buttons["bank_connection_manage"].firstMatch
            reveal(manageBtn2)
            XCTAssertTrue(manageBtn2.waitForExistence(timeout: 5))
            manageBtn2.tap()
            XCTAssertFalse(app.staticTexts["•••• 4455"].waitForExistence(timeout: 1.5), "Rule (d): digits must be cleared on re-enable")
            // Re-aggiungi 4455 per la verifica successiva in Conti collegati
            let addBtn2 = app.buttons["btn_walletAddDigits"].firstMatch
            XCTAssertTrue(addBtn2.waitForExistence(timeout: 5))
            addBtn2.tap()
            let df2 = app.textFields["tf_walletDigitsInput"].firstMatch
            XCTAssertTrue(df2.waitForExistence(timeout: 5))
            df2.tap()
            df2.typeText("4455")
            app.buttons["btn_walletDigitsSave"].firstMatch.tap()
            XCTAssertTrue(app.staticTexts["•••• 4455"].waitForExistence(timeout: 5))
            app.buttons["btn_walletAssocClose"].firstMatch.tap()
            reveal(saveBtn)
            saveBtn.tap()
            XCTAssertTrue(nameField.waitForNonExistence(timeout: 6))
        }

        // 2. Impostazioni -> Automazioni: verifica assenza di «Cosa ha imparato Bucktrail»
        let settingsBtn = app.buttons["Impostazioni"].firstMatch
        XCTAssertTrue(settingsBtn.waitForExistence(timeout: 8))
        settingsBtn.tap()

        let walletSettingsRow = app.buttons["btn_siriBankAutomation"].firstMatch
        reveal(walletSettingsRow)
        XCTAssertTrue(walletSettingsRow.waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["memory_open"].exists, "«Cosa ha imparato Bucktrail» row must be hidden")
        XCTAssertFalse(app.staticTexts["Cosa ha imparato Bucktrail"].exists, "«Cosa ha imparato Bucktrail» text must not appear")

        walletSettingsRow.tap()
        let enableToggle = app.switches["bank_notif_enable_toggle"].firstMatch
        XCTAssertTrue(enableToggle.waitForExistence(timeout: 6))
        saveShot("03-impostazioni-pagamenti-telefono-\(theme)")

        // 3. Guida Wallet
        let guideBtn = app.buttons["btn_bankOpenGuide"].firstMatch
        XCTAssertTrue(guideBtn.waitForExistence(timeout: 5))
        guideBtn.tap()
        XCTAssertTrue(app.buttons["btn_bankGuideClose"].waitForExistence(timeout: 6))
        saveShot("04-guida-wallet-\(theme)")
        app.buttons["btn_bankGuideClose"].firstMatch.tap()

        // 4. Conti collegati
        let linkedBtn = app.buttons["btn_bankAccounts"].firstMatch
        XCTAssertTrue(linkedBtn.waitForExistence(timeout: 5))
        linkedBtn.tap()
        XCTAssertTrue(app.buttons["btn_bankAccounts_close"].waitForExistence(timeout: 6))
        saveShot("05-conti-collegati-\(theme)")
        app.buttons["btn_bankAccounts_close"].firstMatch.tap()

        // 5. Cassetta bozze (Wallet)
        let inboxBtn = app.buttons["btn_bankOpenInbox"].firstMatch
        XCTAssertTrue(inboxBtn.waitForExistence(timeout: 5))
        inboxBtn.tap()
        let simBtn = app.buttons["bank_btn_simulate"].firstMatch
        if simBtn.waitForExistence(timeout: 5) {
            simBtn.tap()
            Thread.sleep(forTimeInterval: 0.6)
        }
        saveShot("06-cassetta-wallet-\(theme)")
    }

    @MainActor
    private func reveal(_ element: XCUIElement) {
        let scroll = app.scrollViews.firstMatch
        for _ in 0..<8 where !(element.exists && element.isHittable) {
            scroll.swipeUp()
        }
    }

    @MainActor
    private func saveShot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.4)
        let shot = app.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        let url = captureDir.appendingPathComponent("\(name).png")
        try? shot.pngRepresentation.write(to: url)
    }
}
