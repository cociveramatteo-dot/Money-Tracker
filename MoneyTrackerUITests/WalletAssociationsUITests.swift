import XCTest

/// S-93a: Verifica UI delle nuove schermate Wallet + nome della carta (Conti → Modifica → Gestisci associazioni,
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
        addName("Buddy")
        XCTAssertTrue(app.staticTexts["BUDDY"].waitForExistence(timeout: 5), "Il nome deve comparire")
        saveShot("02-gestisci-associazioni-\(theme)")

        app.buttons["btn_walletAssocClose"].firstMatch.tap()
        let saveBtn = app.buttons["btn_saveAccount"].firstMatch
        reveal(saveBtn)
        saveBtn.tap()
        XCTAssertTrue(nameField.waitForNonExistence(timeout: 8))

        // Acceso senza nessun nome: al salvataggio si spegne (solo in light per velocità).
        if theme == "light" {
            let row = app.staticTexts["Conto Corrente"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 6))
            row.tap()
            XCTAssertTrue(nameField.waitForExistence(timeout: 6))
            let wt = app.switches["toggle_accountWallet"].firstMatch
            reveal(wt)
            XCTAssertEqual(wt.value as? String, "1", "Con un nome resta acceso")
            let manage = app.buttons["bank_connection_manage"].firstMatch
            reveal(manage)
            manage.tap()
            app.buttons["btn_walletDeleteName_BUDDY"].firstMatch.tap()
            app.buttons["btn_walletAssocClose"].firstMatch.tap()
            reveal(saveBtn)
            saveBtn.tap()
            XCTAssertTrue(nameField.waitForNonExistence(timeout: 6))

            XCTAssertTrue(row.waitForExistence(timeout: 6))
            row.tap()
            XCTAssertTrue(nameField.waitForExistence(timeout: 6))
            reveal(wt)
            XCTAssertEqual(wt.value as? String, "0", "Senza nomi si spegne")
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
    private func addName(_ name: String) {
        let add = app.buttons["btn_walletAddName"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 6), "Aggiungi nome")
        add.tap()
        let field = app.textFields["tf_walletNameInput"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(name)
        app.buttons["btn_walletNameSave"].firstMatch.tap()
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
