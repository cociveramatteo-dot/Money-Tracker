import XCTest

/// Test UI & catture visive rigorose per S-91i (Tour e Guida iOS).
@MainActor
final class GuideS91UITests: MoneyTrackerUITestCase {

    nonisolated private static let outputDir = "/Users/matteo/Desktop/APP/MoneyTracker/.cantiere/tmp/s91-ios-finale"

    override func setUpWithError() throws {
        continueAfterFailure = false
        try? FileManager.default.createDirectory(atPath: Self.outputDir, withIntermediateDirectories: true)
    }

    private func launchApp(
        extraArgs: [String] = [],
        language: String = "it",
        locale: String = "it_IT",
        size: String = "UICTContentSizeCategoryL"
    ) {
        app = XCUIApplication()
        app.launchArguments = [
            "--uitesting",
            "-AppleLanguages", "(\(language))",
            "-AppleLocale", locale,
            "-UIPreferredContentSizeCategoryName", size,
        ] + extraArgs
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func saveShot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.65)
        let img = app.screenshot()
        let attachment = XCTAttachment(screenshot: img)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        let url = URL(fileURLWithPath: Self.outputDir).appendingPathComponent("\(name).png")
        try? img.pngRepresentation.write(to: url)
    }

    // MARK: - 1. Welcome 4 screens + once-only + Skip

    /// S-91r3: pillola «Primi passi» lunga fino a destra in Statistiche; spazio sotto la card in Conti.
    func testPrimiPassiPillAndAccountsSpacing() {
        launchApp(extraArgs: ["-S91PrimiPassi"])
        XCTAssertTrue(app.buttons["tab_conti"].waitForExistence(timeout: 6))
        app.buttons["tab_conti"].tap()
        sleep(2)
        saveShot("90-conti-spazio-it-light")
        app.buttons["tab_statistiche"].tap()
        sleep(2)
        saveShot("90-statistiche-pillola-it-light")
        XCTAssertTrue(element("guide_primiPassi_card").exists)
    }

    func testWelcomeFlowAndOnceOnly() throws {
        launchApp(extraArgs: ["-S91Welcome", "-S91ResetWelcome"])
        XCTAssertTrue(app.otherElements["welcome_screen"].waitForExistence(timeout: 6))
        saveShot("01-welcome-w1-it-light")

        app.buttons["welcome_next"].tap()
        XCTAssertTrue(app.staticTexts["welcome_title_1"].waitForExistence(timeout: 3))
        saveShot("02-welcome-w2-it-light")

        app.buttons["welcome_next"].tap()
        XCTAssertTrue(app.staticTexts["welcome_title_2"].waitForExistence(timeout: 3))
        saveShot("03-welcome-w3-it-light")

        app.buttons["welcome_next"].tap()
        XCTAssertTrue(app.buttons["welcome_start"].waitForExistence(timeout: 3))
        saveShot("04-welcome-w4-it-light")

        app.buttons["welcome_start"].tap()
        XCTAssertTrue(app.buttons["tab_home"].waitForExistence(timeout: 6))

        // Relaunch without reset: welcome MUST NOT appear a second time
        app.terminate()
        launchApp(extraArgs: ["-S91Welcome"])
        XCTAssertTrue(app.buttons["tab_home"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.otherElements["welcome_screen"].exists)
    }

    // MARK: - 2. Chapter 1 Interactive Tour (all 4 steps + real confirm + Done modal)

    func testChapter1TourComplete() throws {
        launchApp(extraArgs: ["-S91StartTour", "basics"])

        // 1.1 Home sentiero
        XCTAssertTrue(element("guide_tour_bubble_1.1").waitForExistence(timeout: 8))
        saveShot("10-tour-1_1-sentiero-it-light")
        app.buttons["guide_tour_next"].tap()

        // 1.2 Da confermare (interactive confirm!)
        XCTAssertTrue(element("guide_tour_bubble_1.2").waitForExistence(timeout: 8))
        saveShot("11-tour-1_2-daconfermare-it-light")
        // Perform real confirm tap inside the spotlight hole if visible, else advance
        let confirmBtn = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'btn_confirmOverdue_'")).firstMatch
        if confirmBtn.waitForExistence(timeout: 2) && confirmBtn.isHittable {
            confirmBtn.tap()
        } else {
            app.buttons["guide_tour_next"].tap()
        }

        // 1.3 Nuovo movimento (inside sheet!)
        XCTAssertTrue(element("guide_tour_bubble_1.3").waitForExistence(timeout: 8))
        saveShot("12-tour-1_3-nuovomov-it-light")
        app.buttons["guide_tour_next"].tap()

        // 1.4 Movimenti riga
        XCTAssertTrue(element("guide_tour_bubble_1.4").waitForExistence(timeout: 8))
        saveShot("13-tour-1_4-movimenti-it-light")
        app.buttons["guide_tour_finish"].tap()

        // Done modal
        XCTAssertTrue(element("guide_chapter_done_basics").waitForExistence(timeout: 8))
        saveShot("14-tour-done-basics-it-light")
        app.buttons["guide_done_returnData"].tap()
        XCTAssertTrue(app.buttons["tab_home"].waitForExistence(timeout: 6))
    }

    // MARK: - 3. Tour Cancel (Salta), Background/Foreground, Rotation & Rapid-Tap Fuzz

    func testTourCancelAndResume() throws {
        launchApp(extraArgs: ["-S91StartTour", "basics"])
        XCTAssertTrue(element("guide_tour_bubble_1.1").waitForExistence(timeout: 8))

        // Background & foreground during tour: step MUST remain intact
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.0)
        app.activate()
        XCTAssertTrue(element("guide_tour_bubble_1.1").waitForExistence(timeout: 6))

        // Rotation fuzz (landscape -> portrait): tour must stay alive without crashing
        let prevOrientation = XCUIDevice.shared.orientation
        defer { XCUIDevice.shared.orientation = prevOrientation }
        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 0.6)
        XCUIDevice.shared.orientation = .portrait
        Thread.sleep(forTimeInterval: 0.6)
        XCTAssertTrue(element("guide_tour_bubble_1.1").waitForExistence(timeout: 6))

        // Rapid double-tap on Next must advance cleanly without crashing
        let nextBtn = app.buttons["guide_tour_next"]
        if nextBtn.exists && nextBtn.isHittable {
            nextBtn.tap()
            if nextBtn.exists && nextBtn.isHittable {
                nextBtn.tap()
            }
        }
        Thread.sleep(forTimeInterval: 0.6)

        // Cancel (Salta) from whichever step is active
        let skipBtn = app.buttons["guide_tour_skip"]
        XCTAssertTrue(skipBtn.waitForExistence(timeout: 6))
        skipBtn.tap()
        XCTAssertFalse(element("guide_tour_bubble_1.1").waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["tab_home"].waitForExistence(timeout: 6))
    }

    // MARK: - 4. Visual Audit: Chapters 2..5, Guida Hub, Gesti utili, Primi passi, Maps, Tips (IT + DE XL)

    func testVisualAuditChapters2To5() throws {
        // Chapter 2
        launchApp(extraArgs: ["-S91StartTour", "planning"])
        XCTAssertTrue(element("guide_tour_bubble_2.1").waitForExistence(timeout: 8))
        saveShot("20-tour-2_1-whatifbtn-it-light")
        app.buttons["guide_tour_next"].tap()

        XCTAssertTrue(element("guide_tour_bubble_2.2").waitForExistence(timeout: 8))
        saveShot("21-tour-2_2-whatif-it-light")
        app.buttons["guide_tour_next"].tap()

        XCTAssertTrue(element("guide_tour_bubble_2.3").waitForExistence(timeout: 8))
        saveShot("22-tour-2_3-budget-it-light")
        app.buttons["guide_tour_next"].tap()

        XCTAssertTrue(element("guide_tour_bubble_2.4").waitForExistence(timeout: 8))
        saveShot("23-tour-2_4-abitudini-it-light")
        app.buttons["guide_tour_finish"].tap()
        XCTAssertTrue(element("guide_chapter_done_planning").waitForExistence(timeout: 8))
        app.buttons["guide_done_nextChapter"].tap()

        // Chapter 3
        XCTAssertTrue(element("guide_tour_bubble_3.1").waitForExistence(timeout: 8))
        saveShot("30-tour-3_1-splitform-it-light")
        app.buttons["guide_tour_next"].tap()

        XCTAssertTrue(element("guide_tour_bubble_3.2").waitForExistence(timeout: 8))
        saveShot("31-tour-3_2-darecuperare-it-light")
        app.buttons["guide_tour_next"].tap()

        XCTAssertTrue(element("guide_tour_bubble_3.3").waitForExistence(timeout: 8))
        saveShot("32-tour-3_3-incassi-it-light")
        app.buttons["guide_tour_finish"].tap()
        XCTAssertTrue(element("guide_chapter_done_splits").waitForExistence(timeout: 8))
        app.buttons["guide_done_nextChapter"].tap()

        // Chapter 4
        XCTAssertTrue(element("guide_tour_bubble_4.1").waitForExistence(timeout: 8))
        saveShot("40-tour-4_1-rettifica-it-light")
        app.buttons["guide_tour_next"].tap()

        XCTAssertTrue(element("guide_tour_bubble_4.2").waitForExistence(timeout: 8))
        saveShot("41-tour-4_2-contigesti-it-light")
        app.buttons["guide_tour_next"].tap()

        XCTAssertTrue(element("guide_tour_bubble_4.3").waitForExistence(timeout: 8))
        saveShot("42-tour-4_3-occhio-it-light")
        app.buttons["guide_tour_next"].tap()

        XCTAssertTrue(element("guide_tour_bubble_4.4").waitForExistence(timeout: 8))
        saveShot("43-tour-4_4-pdf-it-light")
        app.buttons["guide_tour_finish"].tap()
        XCTAssertTrue(element("guide_chapter_done_accounts").waitForExistence(timeout: 8))
        app.buttons["guide_done_nextChapter"].tap()

        // Chapter 5
        XCTAssertTrue(element("guide_tour_bubble_5.1").waitForExistence(timeout: 8))
        saveShot("50-tour-5_1-siri-it-light")
        app.buttons["guide_tour_next"].tap()

        XCTAssertTrue(element("guide_tour_bubble_5.2").waitForExistence(timeout: 8))
        saveShot("51-tour-5_2-backtap-it-light")
        app.buttons["guide_tour_next"].tap()

        XCTAssertTrue(element("guide_tour_bubble_5.3").waitForExistence(timeout: 8))
        saveShot("52-tour-5_3-wallet-it-light")
        app.buttons["guide_tour_finish"].tap()
        XCTAssertTrue(element("guide_chapter_done_automations").waitForExistence(timeout: 8))
    }

    func testVisualAuditGuidaMapsAndTips() throws {
        // 1. Guida Hub + Gesti utili + Rivedi benvenuto + Chapter Picker (fresh 0 completed -> CONSIGLIATO)
        launchApp(extraArgs: ["-S91OpenGuida", "-S91ResetTour"])
        XCTAssertTrue(app.buttons["guide_hub_tour"].waitForExistence(timeout: 8))
        saveShot("60-guida-hub-it-light")

        app.buttons["guide_hub_gestures"].tap()
        XCTAssertTrue(element("guide_gestures_screen").waitForExistence(timeout: 6))
        saveShot("61-guida-gesti-it-light")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["guide_hub_tour"].waitForExistence(timeout: 5))

        // Test "Rivedi il benvenuto"
        let replayBtn = app.buttons["guide_hub_replayWelcome"]
        if !replayBtn.isHittable { app.swipeUp() }
        XCTAssertTrue(replayBtn.waitForExistence(timeout: 4))
        replayBtn.tap()
        XCTAssertTrue(element("welcome_screen").waitForExistence(timeout: 6))
        app.buttons["welcome_skip"].tap()
        XCTAssertTrue(app.buttons["guide_hub_tour"].waitForExistence(timeout: 6))

        // Open Chapter Picker
        if !app.buttons["guide_hub_tour"].isHittable { app.swipeDown() }
        app.buttons["guide_hub_tour"].tap()
        XCTAssertTrue(element("guide_chapter_picker").waitForExistence(timeout: 8))
        saveShot("62-chapter-picker-it-light")
        app.terminate()

        // 2. Primi passi in Home
        launchApp(extraArgs: ["-S91PrimiPassi"])
        XCTAssertTrue(element("guide_primiPassi_card").waitForExistence(timeout: 8))
        saveShot("63-primi-passi-chiusa-it-light")
        // Tendina: si alza (mostra le 5 voci) e si abbassa.
        app.buttons["guide_primiPassi_toggle"].tap()
        XCTAssertTrue(app.buttons["guide_primiPassi_check_tour"].waitForExistence(timeout: 4))
        saveShot("63-primi-passi-aperta-it-light")
        app.buttons["guide_primiPassi_toggle"].tap()
        XCTAssertFalse(app.buttons["guide_primiPassi_check_tour"].waitForExistence(timeout: 1))
        app.terminate()

        // 3. Live Numbered Pin Maps (all 10 maps)
        for mapID in ["homeTop", "homeScroll", "movements", "addTxTop", "addTxOptions", "planning", "statistics", "accounts", "settingsPart1", "settingsPart2"] {
            launchApp(extraArgs: ["-S91ShowMap", mapID])
            XCTAssertTrue(element("guide_map_overlay_\(mapID)").waitForExistence(timeout: 8), "Map \(mapID) not visible")
            saveShot("70-map-\(mapID)-it-light")
            app.terminate()
        }

        // 4. Contextual Tips across Home, Movimenti, Conti, Statistiche
        for tipID in ["t01_sentiero", "t02_whatif", "t11_quick_add", "t12_wallet"] {
            launchApp(extraArgs: ["-S91ShowTip", tipID])
            let tipCard = element("guide_tip_\(tipID)")
            XCTAssertTrue(tipCard.waitForExistence(timeout: 6), "Tip \(tipID) not present")
            var swipes = 0
            while !tipCard.isHittable && swipes < 4 {
                app.swipeUp()
                swipes += 1
                Thread.sleep(forTimeInterval: 0.3)
            }
            saveShot("80-tip-\(tipID)-it-light")
            app.terminate()
        }

        // T04 on Movimenti
        launchApp(extraArgs: ["-S91ShowTip", "t04_movements"])
        XCTAssertTrue(app.buttons["tab_movimenti"].waitForExistence(timeout: 6))
        app.buttons["tab_movimenti"].tap()
        XCTAssertTrue(element("guide_tip_t04_movements").waitForExistence(timeout: 6))
        saveShot("80-tip-t04_movements-it-light")
        app.terminate()

        // T09 on Conti
        launchApp(extraArgs: ["-S91ShowTip", "t09_accounts"])
        XCTAssertTrue(app.buttons["tab_conti"].waitForExistence(timeout: 6))
        app.buttons["tab_conti"].tap()
        XCTAssertTrue(element("guide_tip_t09_accounts").waitForExistence(timeout: 6))
        saveShot("80-tip-t09_accounts-it-light")
        app.terminate()

        // T10 on Statistiche
        launchApp(extraArgs: ["-S91ShowTip", "t10_habits"])
        XCTAssertTrue(app.buttons["tab_statistiche"].waitForExistence(timeout: 6))
        app.buttons["tab_statistiche"].tap()
        let t10 = element("guide_tip_t10_habits")
        XCTAssertTrue(t10.waitForExistence(timeout: 6))
        var swipes = 0
        while !t10.isHittable && swipes < 4 {
            app.swipeUp()
            swipes += 1
            Thread.sleep(forTimeInterval: 0.3)
        }
        saveShot("80-tip-t10_habits-it-light")
        app.terminate()
    }

    func testVisualAuditEmptyStates() throws {
        launchApp(extraArgs: ["-S91EmptyDemo"])
        XCTAssertTrue(app.buttons["tab_home"].waitForExistence(timeout: 8))
        let homeEmpty = app.buttons["home_empty_add"]
        XCTAssertTrue(homeEmpty.waitForExistence(timeout: 6))
        if !homeEmpty.isHittable { app.swipeUp() }
        saveShot("85-empty-home-it-light")

        app.buttons["tab_movimenti"].tap()
        XCTAssertTrue(app.buttons["movements_empty_add"].waitForExistence(timeout: 6))
        saveShot("85-empty-movements-it-light")

        app.buttons["tab_pianifica"].tap()
        XCTAssertTrue(element("budget_list_empty").waitForExistence(timeout: 6))
        saveShot("85-empty-budget-it-light")

        let goalsSeg = app.buttons["planning_goals"]
        XCTAssertTrue(goalsSeg.waitForExistence(timeout: 4))
        goalsSeg.tap()
        XCTAssertTrue(app.buttons["goals_empty_cta"].waitForExistence(timeout: 6))
        saveShot("85-empty-goals-it-light")

        app.buttons["tab_conti"].tap()
        XCTAssertTrue(app.buttons["accounts_empty_cta"].waitForExistence(timeout: 6))
        saveShot("85-empty-accounts-it-light")
    }

    func testVisualAuditDarkMode() throws {
        let previousAppearance = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = previousAppearance }
        XCUIDevice.shared.appearance = .dark

        launchApp(extraArgs: ["-S91Welcome", "-S91ResetWelcome"])
        XCTAssertTrue(element("welcome_screen").waitForExistence(timeout: 8))
        saveShot("95-dark-welcome-w1")
        app.terminate()

        launchApp(extraArgs: ["-S91StartTour", "basics"])
        XCTAssertTrue(element("guide_tour_bubble_1.1").waitForExistence(timeout: 8))
        saveShot("95-dark-tour-1_1")
        app.terminate()

        launchApp(extraArgs: ["-S91ShowMap", "homeTop"])
        XCTAssertTrue(element("guide_map_overlay_homeTop").waitForExistence(timeout: 8))
        saveShot("95-dark-map-homeTop")
        app.terminate()

        launchApp(extraArgs: ["-S91OpenGuida", "-S91ResetTour"])
        XCTAssertTrue(app.buttons["guide_hub_tour"].waitForExistence(timeout: 8))
        saveShot("95-dark-guida-hub")
        app.terminate()

        launchApp(extraArgs: ["-S91ShowTip", "t01_sentiero"])
        XCTAssertTrue(element("guide_tip_t01_sentiero").waitForExistence(timeout: 8))
        saveShot("95-dark-tip-t01")
    }

    func testVisualAuditGermanXL() throws {
        // German XL: Welcome W1 + Tour 1.1 + Guida Hub
        launchApp(
            extraArgs: ["-S91Welcome", "-S91ResetWelcome"],
            language: "de",
            locale: "de_DE",
            size: "UICTContentSizeCategoryXL"
        )
        XCTAssertTrue(element("welcome_screen").waitForExistence(timeout: 8))
        saveShot("90-welcome-w1-de-xl")
        app.terminate()

        launchApp(
            extraArgs: ["-S91StartTour", "basics"],
            language: "de",
            locale: "de_DE",
            size: "UICTContentSizeCategoryXL"
        )
        XCTAssertTrue(element("guide_tour_bubble_1.1").waitForExistence(timeout: 8))
        saveShot("91-tour-1_1-de-xl")
        app.terminate()

        launchApp(
            extraArgs: ["-S91OpenGuida"],
            language: "de",
            locale: "de_DE",
            size: "UICTContentSizeCategoryXL"
        )
        XCTAssertTrue(app.buttons["guide_hub_tour"].waitForExistence(timeout: 8))
        saveShot("92-guida-hub-de-xl")
    }

    // MARK: - S-91s: pulsante «?» contestuale in Movimenti e Conti

    func testContextualHelpButtons() throws {
        for (language, locale, size, suffix) in [
            ("it", "it_IT", "UICTContentSizeCategoryL", "it-light"),
            ("de", "de_DE", "UICTContentSizeCategoryXXXL", "de-xxxl"),
        ] {
            launchApp(extraArgs: ["-S91ResetTour"], language: language, locale: locale, size: size)
            XCTAssertTrue(app.buttons["tab_movimenti"].waitForExistence(timeout: 8))
            app.buttons["tab_movimenti"].tap()
            // Movimenti: nessun «?» (tolto su richiesta di Matteo, 2026-12-10)
            XCTAssertFalse(element("btn_movementsMapHelp").exists)

            app.buttons["tab_conti"].tap()
            XCTAssertTrue(element("btn_accountsMapHelp").waitForExistence(timeout: 5))
            saveShot("96-help-conti-\(suffix)")
            element("btn_accountsMapHelp").tap()
            XCTAssertTrue(element("guide_map_overlay_accounts").waitForExistence(timeout: 6))
            saveShot("96-help-conti-mappa-\(suffix)")
            app.buttons["guide_map_close"].tap()

            // S-91r: «?» anche in Home, Statistiche, Pianifica e Nuovo movimento
            for (tab, button, map) in [
                ("tab_home", "btn_homeMapHelp", "homeTop"),
                ("tab_statistiche", "btn_statisticsMapHelp", "statistics"),
                ("tab_pianifica", "btn_planningMapHelp", "planning"),
            ] {
                app.buttons[tab].tap()
                XCTAssertTrue(element(button).waitForExistence(timeout: 5), button)
                saveShot("96-help-\(map)-\(suffix)")
                element(button).tap()
                XCTAssertTrue(element("guide_map_overlay_\(map)").waitForExistence(timeout: 6), map)
                saveShot("96-help-\(map)-mappa-\(suffix)")
                app.buttons["guide_map_close"].tap()
            }
            app.buttons["tab_home"].tap()
            app.buttons["fabButton"].tap()
            app.buttons["fabMenu_addTransaction"].tap()
            XCTAssertTrue(element("btn_addTxMapHelp").waitForExistence(timeout: 6))
            saveShot("96-help-addtx-\(suffix)")
            element("btn_addTxMapHelp").tap()
            XCTAssertTrue(element("guide_map_overlay_addTxTop").waitForExistence(timeout: 8))
            saveShot("96-help-addtx-mappa-\(suffix)")
            app.terminate()
        }
    }

    /// 2026-12-10: la mappa «?» si chiude da sola (come «Chiudi») se cambio scheda o chiudo Impostazioni.
    func testMapClosesOnTabChangeAndSettingsClose() throws {
        launchApp(extraArgs: ["-S91ResetTour"], language: "it", locale: "it_IT", size: "UICTContentSizeCategoryL")
        XCTAssertTrue(app.buttons["tab_statistiche"].waitForExistence(timeout: 8))
        app.buttons["tab_statistiche"].tap()
        XCTAssertTrue(element("btn_statisticsMapHelp").waitForExistence(timeout: 5))
        element("btn_statisticsMapHelp").tap()
        XCTAssertTrue(element("guide_map_overlay_statistics").waitForExistence(timeout: 8))
        saveShot("97-mappa-statistiche-aperta")
        app.buttons["guide_map_toggle"].tap()
        saveShot("97-mappa-statistiche-pillola")
        app.buttons["guide_map_toggle"].tap()
        app.buttons["tab_pianifica"].tap()
        XCTAssertTrue(waitForDisappearance(element("guide_map_overlay_statistics"), timeout: 5))

        app.buttons["tab_conti"].tap()
        XCTAssertTrue(element("btn_accountsMapHelp").waitForExistence(timeout: 5))
        element("btn_accountsMapHelp").tap()
        XCTAssertTrue(element("guide_map_overlay_accounts").waitForExistence(timeout: 8))
        saveShot("97-mappa-conti-aperta")
        app.buttons["guide_map_toggle"].tap()
        saveShot("97-mappa-conti-pillola")
        app.buttons["guide_map_toggle"].tap()
        app.buttons["tab_home"].tap()
        XCTAssertTrue(waitForDisappearance(element("guide_map_overlay_accounts"), timeout: 5))
    }

    /// Cambio password in Impostazioni: criteri in tempo reale, «Conferma» grigio→nero, errori, esito. Mockup salvati.
    func testChangePasswordFlow() throws {
        launchApp(extraArgs: ["-S91ResetTour", "-UIChangePassword"], language: "it", locale: "it_IT", size: "UICTContentSizeCategoryL")
        XCTAssertTrue(app.buttons["tab_movimenti"].waitForExistence(timeout: 8))
        app.buttons["tab_movimenti"].tap()
        XCTAssertTrue(element("btn_openSettings").waitForExistence(timeout: 5))
        element("btn_openSettings").tap()
        let row = app.buttons["btn_changePassword"]
        for _ in 0..<12 where !row.exists || !row.isHittable { app.swipeUp() }
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        saveShot("pwd-01-riga-impostazioni")
        row.tap()

        let confirm = app.buttons["btn_changePwdConfirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertFalse(confirm.isEnabled, "con il form vuoto Conferma deve essere spento")
        saveShot("pwd-02-vuoto")

        func type(_ id: String, _ text: String) {
            let f = app.secureTextFields[id].exists ? app.secureTextFields[id] : app.textFields[id]
            f.tap(); f.typeText(text)
        }
        type("field_changePwdCurrent", "Sbagliata-1")
        type("field_changePwdNew", "ciao12")
        type("field_changePwdRepeat", "ciao")
        XCTAssertFalse(confirm.isEnabled)
        XCTAssertTrue(element("changePwd_mismatch").waitForExistence(timeout: 2))
        saveShot("pwd-03-criteri-parziali")

        // tutto giusto tranne la password attuale (errata): si preme ma non passa
        for id in ["field_changePwdNew", "field_changePwdRepeat"] {
            let f = app.secureTextFields[id].exists ? app.secureTextFields[id] : app.textFields[id]
            f.tap(); f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12))
        }
        type("field_changePwdNew", "Ciao-1234")
        type("field_changePwdRepeat", "Ciao-1234")
        XCTAssertTrue(confirm.isEnabled, "criteri soddisfatti e password uguali: Conferma attivo")
        saveShot("pwd-04-pronto")
        confirm.tap()
        XCTAssertTrue(element("changePwd_error").waitForExistence(timeout: 5), "la password attuale errata deve dare errore")
        saveShot("pwd-05-attuale-errata")

    }

    /// Password attuale giusta: schermata «Fatto» con la spunta, poi si chiude.
    func testChangePasswordSuccess() throws {
        launchApp(extraArgs: ["-S91ResetTour", "-UIChangePassword"], language: "it", locale: "it_IT", size: "UICTContentSizeCategoryL")
        app.buttons["tab_movimenti"].tap()
        element("btn_openSettings").tap()
        let row = app.buttons["btn_changePassword"]
        for _ in 0..<12 where !row.exists || !row.isHittable { app.swipeUp() }
        row.tap()
        let confirm = app.buttons["btn_changePwdConfirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        func type(_ id: String, _ text: String) {
            let f = app.secureTextFields[id].exists ? app.secureTextFields[id] : app.textFields[id]
            f.tap(); f.typeText(text)
        }
        type("field_changePwdCurrent", "Vecchia-1")
        type("field_changePwdNew", "Ciao-1234")
        type("field_changePwdRepeat", "Ciao-1234")
        XCTAssertTrue(confirm.isEnabled)
        confirm.tap()
        XCTAssertTrue(element("changePwd_done").waitForExistence(timeout: 6), "esito positivo: schermata «Fatto»")
        saveShot("pwd-06-fatto")
        app.buttons["btn_changePwdDone"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
    }

    /// «Password dimenticata?» sotto il primo campo apre il foglio con l'email del conto.
    func testChangePasswordForgotLink() throws {
        launchApp(extraArgs: ["-S91ResetTour", "-UIChangePassword"], language: "it", locale: "it_IT", size: "UICTContentSizeCategoryL")
        app.buttons["tab_movimenti"].tap()
        element("btn_openSettings").tap()
        let row = app.buttons["btn_changePassword"]
        for _ in 0..<12 where !row.exists || !row.isHittable { app.swipeUp() }
        row.tap()
        let forgot = app.buttons["btn_changePwdForgot"]
        XCTAssertTrue(forgot.waitForExistence(timeout: 5))
        forgot.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.alerts.firstMatch.textFields.firstMatch.value as? String == "matteo@esempio.it")
        saveShot("pwd-07-password-dimenticata")
    }

    private func waitForDisappearance(_ el: XCUIElement, timeout: TimeInterval) -> Bool {
        let p = NSPredicate(format: "exists == false")
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: p, object: el)], timeout: timeout) == .completed
    }

    /// 2026-12-10 (COPIA): «?» dentro Impostazioni apre la mappa lì, senza chiudere/riaprire le Impostazioni;
    /// il «+» aperto scurisce tutto lo schermo (nessuna fascia chiara sopra/sotto).
    func testSettingsHelpOpensMapInPlaceAndFabDimsFullScreen() throws {
        launchApp(extraArgs: ["-S91ResetTour"], language: "it", locale: "it_IT", size: "UICTContentSizeCategoryL")
        XCTAssertTrue(app.buttons["tab_home"].waitForExistence(timeout: 8))
        app.buttons["fabButton"].tap()
        XCTAssertTrue(app.buttons["fabMenu_addTransaction"].waitForExistence(timeout: 3))
        saveShot("98-fab-aperto-pieno-schermo")
        // Tocco su un punto qualunque dello sfondo scuro (in alto a sinistra): il menu si richiude.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.2)).tap()
        Thread.sleep(forTimeInterval: 1.0)
        saveShot("98-fab-dopo-tocco-sfondo")
        XCTAssertTrue(waitForDisappearance(app.buttons["fabMenu_addTransaction"], timeout: 4))

        app.buttons["tab_movimenti"].tap()
        XCTAssertTrue(element("btn_openSettings").waitForExistence(timeout: 5))
        element("btn_openSettings").tap()
        XCTAssertTrue(element("btn_settingsMapHelp").waitForExistence(timeout: 6))
        let settingsMarker = element("btn_settingsMapHelp")
        settingsMarker.tap()
        // La mappa compare subito, nella stessa schermata (nessun «chiudi e riapri»).
        XCTAssertTrue(element("guide_map_overlay_settingsPart1").waitForExistence(timeout: 3))
        saveShot("98-impostazioni-mappa")
    }
}
