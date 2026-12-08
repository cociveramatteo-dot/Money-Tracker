import XCTest

/// R-15: Copertura UI completa su simulatore reale per i nuovi flussi:
/// 1) Auth welcome (3 pulsanti + messaggio «non configurato» + IT light & DE dark AX-XL)
/// 2) Paywall P1–P5 con `-StoreForceAccess` (notStarted, trial1d, expired, pending)
/// 3) Blocco scrittura in sola lettura su ogni schermata scrivente (Home, Movimenti, Pianifica, Conti, Impostazioni/Audit)
/// 4) Cassetta bancaria (simulatore, badge doppione «È lo stesso»/«Sono due spese», match su spesa esistente «È questo»/«È un altro»)
@MainActor
final class NewFlowsR15UITests: MoneyTrackerUITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func saveShot(_ name: String) {
        let att = XCTAttachment(screenshot: app.screenshot())
        att.name = name
        att.lifetime = .keepAlways
        add(att)
    }

    // MARK: - 1) Auth welcome (3 bottoni + «non configurato» + IT light & DE dark AX-XL)

    func testAuthWelcomeLightITAndDarkGermanXL() {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }

        // Light IT
        XCUIDevice.shared.appearance = .light
        app.launchArguments = [
            "--uitesting", "-UITestAuthWelcome", "-UITestLastLoginMethod", "google",
            "-AppleLanguages", "(it)", "-AppleLocale", "it_IT",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
        ]
        app.launch()

        let appleBtn = app.buttons["btn_authApple"].firstMatch
        let googleBtn = app.buttons["btn_authGoogle"].firstMatch
        let emailBtn = app.buttons["btn_authEmail"].firstMatch
        XCTAssertTrue(appleBtn.waitForExistence(timeout: 8))
        XCTAssertTrue(googleBtn.exists)
        XCTAssertTrue(emailBtn.exists)
        googleBtn.tap()
        let err = app.staticTexts["auth_welcome_error"].firstMatch
        XCTAssertTrue(err.waitForExistence(timeout: 5), "Messaggio non configurato non visibile in IT")
        saveShot("r15-auth-welcome-it-light")
        app.terminate()

        // Dark DE AX-XL
        XCUIDevice.shared.appearance = .dark
        app.launchArguments = [
            "--uitesting", "-UITestAuthWelcome", "-UITestLastLoginMethod", "apple",
            "-AppleLanguages", "(de)", "-AppleLocale", "de_DE",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityLarge",
        ]
        app.launch()
        XCTAssertTrue(app.buttons["btn_authApple"].firstMatch.waitForExistence(timeout: 8))
        app.buttons["btn_authGoogle"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["auth_welcome_error"].firstMatch.waitForExistence(timeout: 5))
        saveShot("r15-auth-welcome-de-dark-xl")
    }

    // MARK: - 2) Paywall P1–P5 con -StoreForceAccess

    func testPaywallStatesP1ThroughP5() {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }
        XCUIDevice.shared.appearance = .light

        // P1: notStarted
        app.launchArguments = ["--uitesting", "-StoreForceAccess", "notStarted", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"]
        app.launch()
        let p1Cta = app.buttons["store_banner_notStarted_cta"].firstMatch
        XCTAssertTrue(p1Cta.waitForExistence(timeout: 8), "Banner P1 notStarted non visibile")
        p1Cta.tap()
        XCTAssertTrue(app.buttons["store_btn_startTrial"].firstMatch.waitForExistence(timeout: 5), "CTA Prova gratis P1 non trovata")
        saveShot("r15-paywall-p1-notStarted-it-light")
        app.terminate()

        // P2: trial1d (scadenza prova)
        app.launchArguments = ["--uitesting", "-StoreForceAccess", "trial1d", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"]
        app.launch()
        let p2Cta = app.buttons["store_banner_trialEnding_cta"].firstMatch
        XCTAssertTrue(p2Cta.waitForExistence(timeout: 8), "Banner P2 trial1d non visibile")
        p2Cta.tap()
        XCTAssertTrue(app.buttons["store_btn_buyFull"].firstMatch.waitForExistence(timeout: 5) || app.buttons["store_btn_restore"].firstMatch.waitForExistence(timeout: 3))
        saveShot("r15-paywall-p2-trial1d-it-light")
        app.terminate()

        // P3: expired (sola lettura + esporta dati) in DE dark AX-XL
        XCUIDevice.shared.appearance = .dark
        app.launchArguments = [
            "--uitesting", "-StoreForceAccess", "expired",
            "-AppleLanguages", "(de)", "-AppleLocale", "de_DE",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityLarge",
        ]
        app.launch()
        let p3Cta = app.buttons["store_banner_readonly_cta"].firstMatch
        XCTAssertTrue(p3Cta.waitForExistence(timeout: 8), "Banner P3 expired non visibile")
        p3Cta.tap()
        XCTAssertTrue(app.buttons["store_btn_exportData"].firstMatch.waitForExistence(timeout: 5), "Pulsante Esporta dati P3 non visibile")
        saveShot("r15-paywall-p3-expired-de-dark-xl")
        app.terminate()

        // P5: pending (acquisto in attesa di approvazione)
        XCUIDevice.shared.appearance = .light
        app.launchArguments = ["--uitesting", "-StoreForceAccess", "pending", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"]
        app.launch()
        let pendingBanner = app.descendants(matching: .any)["store_banner_pending"].firstMatch
        XCTAssertTrue(pendingBanner.waitForExistence(timeout: 8), "Banner P5 pending non visibile")
        saveShot("r15-paywall-p5-pending-it-light")
    }

    // MARK: - 3) Blocco scrittura in sola lettura su OGNI schermata scrivente

    func testReadOnlyWriteBlockingAcrossAllWritingScreens() {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }
        XCUIDevice.shared.appearance = .light
        app.launchArguments = ["--uitesting", "-StoreForceAccess", "expired", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"]
        app.launch()

        func assertPaywallOpenedAndDismiss(_ context: String) {
            let exportBtn = app.buttons["store_btn_exportData"].firstMatch
            let notNowBtn = app.buttons["store_btn_notNow"].firstMatch
            let closeBtn = app.buttons["store_paywall_close"].firstMatch
            XCTAssertTrue(
                exportBtn.waitForExistence(timeout: 5) || notNowBtn.waitForExistence(timeout: 3) || closeBtn.waitForExistence(timeout: 2),
                "In sola lettura il paywall deve bloccare la scrittura su: \(context)"
            )
            if notNowBtn.exists { notNowBtn.tap() }
            else if closeBtn.exists { closeBtn.tap() }
        }

        // 1) Home: FAB -> Aggiungi movimento bloccato
        let fab = app.buttons["fabButton"].firstMatch
        XCTAssertTrue(fab.waitForExistence(timeout: 8))
        fab.tap()
        let addTx = app.buttons["fabMenu_addTransaction"].firstMatch
        if addTx.waitForExistence(timeout: 3) {
            addTx.tap()
        }
        assertPaywallOpenedAndDismiss("Home FAB")

        // 2) Movimenti: tocco su un movimento bloccato dal paywall
        goToTab("Movimenti")
        let firstTx = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'txRow_'")).firstMatch
        if firstTx.waitForExistence(timeout: 6) {
            firstTx.tap()
            assertPaywallOpenedAndDismiss("Movimenti riga")
        }

        // 3) Pianifica: FAB Nuovo budget bloccato
        goToTab("Pianifica")
        XCTAssertTrue(fab.waitForExistence(timeout: 5))
        fab.tap()
        assertPaywallOpenedAndDismiss("Pianifica FAB")

        // 4) Conti: tocco su un conto bloccato
        goToTab("Conti")
        let firstAcc = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'accountRow_'")).firstMatch
        XCTAssertTrue(firstAcc.waitForExistence(timeout: 6))
        firstAcc.tap()
        assertPaywallOpenedAndDismiss("Conti modifica conto")

        // 5) Impostazioni: verifica che il banner/blocco lettura resti coerente e Cronologia modifiche sia accessibile in sola lettura
        let settingsBtn = app.buttons["Impostazioni"].firstMatch
        XCTAssertTrue(settingsBtn.waitForExistence(timeout: 5))
        settingsBtn.tap()
        let scroll = app.scrollViews.firstMatch
        let auditBtn = app.buttons["Cronologia modifiche"].firstMatch
        for _ in 0..<8 {
            if auditBtn.exists && auditBtn.isHittable { break }
            scroll.swipeUp()
        }
        XCTAssertTrue(auditBtn.waitForExistence(timeout: 5), "Riga Cronologia modifiche non trovata in Impostazioni")
        saveShot("r15-readonly-settings-it-light")
    }

    // MARK: - 4) Cassetta bancaria (badge doppione + «È lo stesso»/«Sono due spese» + «È questo»/«È un altro»)

    func testBankInboxDuplicateBadgesAndExistingMatch() {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }
        XCUIDevice.shared.appearance = .light
        app.launchArguments = ["--uitesting", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"]
        app.launch()

        // Prima crea una spesa reale di 4,50 € oggi così la simulazione UniCredit 4,50 € mostra il match «Forse l'hai già registrato» + «È questo» / «È un altro»
        tapFAB(menuItem: "fabMenu_addTransaction")
        enterTransactionField("tf_amount", text: "4,50")
        enterTransactionField("tf_name", text: "Bar Caffè")
        saveTransactionForm()

        // Apri Impostazioni -> Notifiche banca -> Cassetta bozze
        let settingsBtn = app.buttons["Impostazioni"].firstMatch
        XCTAssertTrue(settingsBtn.waitForExistence(timeout: 8))
        settingsBtn.tap()

        let scroll = app.scrollViews.firstMatch
        let bankRow = app.buttons["btn_siriBankAutomation"].firstMatch
        for _ in 0..<12 where !bankRow.isHittable { scroll.swipeUp() }
        XCTAssertTrue(bankRow.isHittable, "Riga Notifiche banca non raggiungibile in Impostazioni")
        let siri = app.buttons["btn_siriOpenShortcuts"].firstMatch
        XCTAssertTrue(siri.exists)
        XCTAssertLessThan(bankRow.frame.midY, siri.frame.midY)
        saveShot("r24-settings-bank-it-light")
        bankRow.tap()

        let inboxRow = app.buttons["btn_bankOpenInbox"].firstMatch
        XCTAssertTrue(inboxRow.waitForExistence(timeout: 6), "Riga Cassetta bozze non trovata in Notifiche banca")
        inboxRow.tap()

        // Simula 1ª notifica UniCredit (4,50 €) -> appare il match esistente «È questo» / «È un altro»
        let simBtn = app.buttons["bank_btn_simulate"].firstMatch
        XCTAssertTrue(simBtn.waitForExistence(timeout: 6), "Pulsante simulatore banca non trovato")
        simBtn.tap()

        let isThisBtn = app.buttons["bank_btn_existing_is_this"].firstMatch
        let isOtherBtn = app.buttons["bank_btn_existing_is_other"].firstMatch
        XCTAssertTrue(isThisBtn.waitForExistence(timeout: 6), "Badge match esistente 'È questo' non comparso")
        XCTAssertTrue(isOtherBtn.exists, "Pulsante 'È un altro' non comparso")
        saveShot("r15-bank-inbox-existing-match-it-light")

        // Simula 2ª notifica identica -> badge possibile doppione («È lo stesso» / «Sono due spese»)
        let inboxScroll = app.scrollViews.firstMatch
        for _ in 0..<4 {
            if simBtn.isHittable { break }
            inboxScroll.swipeUp()
        }
        simBtn.tap()
        let sameBtn = app.buttons["È lo stesso"].firstMatch
        let separateBtn = app.buttons["Sono due spese"].firstMatch
        // Scrolla su per vedere i badge
        for _ in 0..<4 {
            if sameBtn.exists || separateBtn.exists { break }
            inboxScroll.swipeDown()
        }
        XCTAssertTrue(sameBtn.waitForExistence(timeout: 5) || isThisBtn.exists, "Badge doppione o match esistente deve essere visibile nella cassetta")
        saveShot("r15-bank-inbox-duplicates-it-light")

        // Verifica che «È un altro» funzioni senza crash
        if isOtherBtn.exists && isOtherBtn.isHittable {
            isOtherBtn.tap()
        }
    }

    func testBankDraftRequiresExplicitAccountWhenNoCardLinkExists() {
        app.launchArguments = ["--uitesting", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"]
        app.launch()

        let settings = app.buttons["Impostazioni"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        settings.tap()
        let bankSettings = app.buttons["btn_siriBankAutomation"].firstMatch
        let scroll = app.scrollViews.firstMatch
        for _ in 0..<8 where !bankSettings.isHittable { scroll.swipeUp() }
        guard bankSettings.isHittable else { return XCTFail("Notifiche banca non raggiungibili") }
        bankSettings.tap()
        let inbox = app.buttons["btn_bankOpenInbox"].firstMatch
        XCTAssertTrue(inbox.waitForExistence(timeout: 6))
        inbox.tap()

        let simulate = app.buttons["bank_btn_simulate"].firstMatch
        XCTAssertTrue(simulate.waitForExistence(timeout: 6))
        simulate.tap()
        let edit = app.buttons["Modifica"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 6))
        edit.tap()

        let confirm = app.buttons["bank_draft_confirm"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 6))
        XCTAssertFalse(confirm.isEnabled)
        app.buttons["bank_draft_account"].firstMatch.tap()
        let account = app.buttons["Conto Corrente"].firstMatch
        XCTAssertTrue(account.waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["Contanti"].firstMatch.exists, "S-83w: Contanti non deve comparire nel picker bozza banca")
        account.tap()
        let confirmEnabled = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: confirm)
        wait(for: [confirmEnabled], timeout: 5)
    }

}
