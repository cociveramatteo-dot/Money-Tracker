import XCTest

@MainActor
final class SplitFlowUITests: MoneyTrackerUITestCase {

    override func setUpWithError() throws {
        try super.setUpWithError()
        addUIInterruptionMonitor(withDescription: "System Keyboard Alert") { alert in
            let ok = alert.buttons.firstMatch
            if ok.exists {
                ok.tap()
                return true
            }
            return false
        }
    }

    // MARK: - §14.3 End-to-End Core Flow (80/3, Home, Payment + Excess, Settle, Archive, Reopen, Offset)

    func testSplitRowHomeDetailPaymentExcessSettleArchiveReopen() throws {
        let expenseName = "Cena pizzeria"
        // Totale «Da recuperare» prima della spesa: la demo (S-80o) può avere già crediti aperti.
        goToTab("Home")
        let baselineHero = app.descendants(matching: .any)["home_openCredits"]
        let baseline = baselineHero.waitForExistence(timeout: 3) ? (firstItalianAmount(in: baselineHero.label) ?? 0) : 0
        let expectedTotal = italianAmount(baseline + Decimal(string: "53.32")!)
        createEqualSplitExpense(name: expenseName, amount: "80", people: ["Marco", "Anna"])

        // 1. Movimenti: verifica sottoriga "tua quota 26,68 €" e barretta
        let row = scrollToTransactionRow(named: expenseName)
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Riga spesa divisa non trovata in Movimenti")
        let shareText = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '26,68'")).firstMatch
        XCTAssertTrue(shareText.waitForExistence(timeout: 5), "Attesa tua quota 26,68 nella riga spesa divisa")

        // 2. Home: hero "+53,32 € da recuperare" e card "Da recuperare" chiusa/aperta
        goToTab("Home")
        let heroCredits = app.descendants(matching: .any)["home_openCredits"]
        XCTAssertTrue(heroCredits.waitForExistence(timeout: 5), "Pill crediti nell'hero non visibile")
        XCTAssertTrue(heroCredits.label.contains(expectedTotal), "Hero crediti non mostra \(expectedTotal): \(heroCredits.label)")

        let openCardToggle = scrollToElement(app.buttons["home_openCreditsCard_toggle"])
        XCTAssertTrue(openCardToggle.waitForExistence(timeout: 5), "Card Da recuperare non trovata in Home")
        XCTAssertTrue(openCardToggle.label.contains(expectedTotal), "Totale Da recuperare atteso \(expectedTotal): \(openCardToggle.label)")

        // Espandi card Da recuperare (può essere già aperta da @AppStorage) e apri il dettaglio toccando la card interna
        if (openCardToggle.value as? String) != "Aperto" {
            openCardToggle.tap()
        }
        let creditRow = scrollToElement(app.buttons["home_openCreditRow_\(expenseName)"])
        XCTAssertTrue(creditRow.waitForExistence(timeout: 5), "Riga interna Da recuperare non apparsa dopo espansione")
        creditRow.tap()

        // 3. Dettaglio credito: verifica KPI iniziali
        XCTAssertTrue(app.staticTexts["splitDetail_expenseName"].waitForExistence(timeout: 5))
        let kpiRemaining = app.descendants(matching: .any)["splitDetail_kpi_remaining"]
        XCTAssertTrue(kpiRemaining.label.contains("53,32"), "KPI Da recuperare atteso 53,32: \(kpiRemaining.label)")

        // 4. Foglio incasso su Marco con eccedenza (30,00 su 26,66 -> 3,34 eccedenza) su un altro conto
        let recordBtn = app.buttons["btn_splitDetail_recordPayment_0"]
        XCTAssertTrue(recordBtn.waitForExistence(timeout: 5))
        recordBtn.tap()

        let amountField = app.textFields["tf_splitPayment_amount"]
        XCTAssertTrue(amountField.waitForExistence(timeout: 5))
        replaceText(in: amountField, with: "30")
        dismissKeyboardIfPresent()

        let excessWarning = app.descendants(matching: .any)["splitPayment_excessWarning"]
        XCTAssertTrue(excessWarning.waitForExistence(timeout: 5), "Banner avviso eccedenza non visibile")
        XCTAssertTrue(excessWarning.label.contains("3,34"), "Eccedenza 3,34 non indicata: \(excessWarning.label)")

        // Seleziona un conto diverso da quello predefinito (Carta / Risparmi)
        let cardChip = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'chip_splitPayment_account_'")).element(boundBy: 1)
        if cardChip.waitForExistence(timeout: 3) {
            cardChip.tap()
        }

        let savePaymentBtn = app.buttons["btn_saveSplitPayment"]
        XCTAssertTrue(savePaymentBtn.waitForExistence(timeout: 3))
        scrollSheetDownTo(savePaymentBtn)
        savePaymentBtn.tap()

        // 5. Dettaglio aggiornato: credito sceso a 26,66 e incasso visibile con eccedenza
        XCTAssertTrue(
            waitForPredicate(NSPredicate(format: "label CONTAINS '26,66'"), on: kpiRemaining, timeout: 5),
            "Credito non sceso a 26,66 dopo incasso: \(kpiRemaining.label)"
        )
        let paymentRow = scrollDetailTo(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'splitDetail_payment_'")).firstMatch)
        XCTAssertTrue(paymentRow.waitForExistence(timeout: 5), "Riga incasso registrato non trovata nel dettaglio")
        XCTAssertTrue(paymentRow.label.contains("3,34"), "Badge eccedenza 3,34 non presente nella riga incasso: \(paymentRow.label)")

        // 6. Saldato manuale su Anna -> stato Saldato, poi Riapri -> torna Aperto (26,66)
        scrollDetailToTop()
        let markSettledAnna = scrollDetailTo(app.buttons["btn_splitDetail_markSettled_1"])
        XCTAssertTrue(markSettledAnna.waitForExistence(timeout: 5))
        markSettledAnna.tap()

        let statusBadge = app.descendants(matching: .any)["splitDetail_statusBadge"]
        XCTAssertTrue(
            waitForPredicate(NSPredicate(format: "label CONTAINS 'Saldato'"), on: statusBadge, timeout: 5),
            "Stato non passato a Saldato: \(statusBadge.label)"
        )
        XCTAssertTrue(kpiRemaining.label.contains("0,00"), "Credito non azzerato quando saldato: \(kpiRemaining.label)")

        let reopenAnna = app.buttons["btn_splitDetail_reopenPerson_1"]
        XCTAssertTrue(reopenAnna.waitForExistence(timeout: 5))
        reopenAnna.tap()
        XCTAssertTrue(
            waitForPredicate(NSPredicate(format: "label CONTAINS '26,66'"), on: kpiRemaining, timeout: 5),
            "Credito non riaperto a 26,66: \(kpiRemaining.label)"
        )

        // 7. Archivia -> tua quota sale retroattivamente a 53,34 (80 - 26,66), poi Ripristina -> torna 26,68 / 26,66
        let archiveBtn = scrollDetailTo(app.buttons["btn_splitDetail_archive"])
        XCTAssertTrue(archiveBtn.waitForExistence(timeout: 5))
        archiveBtn.tap()

        scrollDetailToTop()
        let kpiShare = app.descendants(matching: .any)["splitDetail_kpi_share"]
        XCTAssertTrue(
            waitForPredicate(NSPredicate(format: "label CONTAINS '53,34'"), on: kpiShare, timeout: 5),
            "Tua quota non salita a 53,34 dopo Archivia: \(kpiShare.label)"
        )

        let restoreBtn = scrollDetailTo(app.buttons["btn_splitDetail_restore"])
        XCTAssertTrue(restoreBtn.waitForExistence(timeout: 5))
        restoreBtn.tap()
        scrollDetailToTop()
        XCTAssertTrue(
            waitForPredicate(NSPredicate(format: "label CONTAINS '26,66'"), on: kpiRemaining, timeout: 5),
            "Credito non ripristinato a 26,66: \(kpiRemaining.label)"
        )

        // 8. Compensazione (offset, caso 9) su Anna per 10,00 -> residuo scende a 16,66
        scrollDetailToTop()
        let recordAnnaBtn = app.buttons["btn_splitDetail_recordPayment_1"]
        XCTAssertTrue(recordAnnaBtn.waitForExistence(timeout: 5))
        recordAnnaBtn.tap()

        let offsetAmount = app.textFields["tf_splitPayment_amount"]
        XCTAssertTrue(offsetAmount.waitForExistence(timeout: 5))
        replaceText(in: offsetAmount, with: "10")
        dismissKeyboardIfPresent()

        let offsetToggle = app.switches["toggle_splitPayment_offset"]
        scrollSheetDownTo(offsetToggle)
        XCTAssertTrue(offsetToggle.waitForExistence(timeout: 3))
        offsetToggle.tap()
        // Con compensato acceso i chip conto spariscono
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'chip_splitPayment_account_'")).firstMatch.exists)

        let saveOffsetBtn = app.buttons["btn_saveSplitPayment"]
        scrollSheetDownTo(saveOffsetBtn)
        saveOffsetBtn.tap()

        XCTAssertTrue(
            waitForPredicate(NSPredicate(format: "label CONTAINS '16,66'"), on: kpiRemaining, timeout: 5),
            "Credito non sceso a 16,66 dopo compensazione: \(kpiRemaining.label)"
        )
    }

    // MARK: - §14.3 Eliminazioni: Caso 13 (rimborso) + A9 / Caso 12 (entrambe le scelte)

    /// S-80s: doppio tocco su «Salva» nel foglio incasso → un solo incasso e un solo movimento di rimborso.
    func testDoubleTapOnSavePaymentRecordsOnePayment() throws {
        let expenseName = "Doppio tocco S80s"
        createEqualSplitExpense(name: expenseName, amount: "40", people: ["Luca"])
        let row = scrollToTransactionRow(named: expenseName)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()

        let recordBtn = app.buttons["btn_splitDetail_recordPayment_0"]
        XCTAssertTrue(recordBtn.waitForExistence(timeout: 5))
        recordBtn.tap()
        let amountField = app.textFields["tf_splitPayment_amount"]
        XCTAssertTrue(amountField.waitForExistence(timeout: 5))
        replaceText(in: amountField, with: "5")
        dismissKeyboardIfPresent()
        let save = app.buttons["btn_saveSplitPayment"]
        XCTAssertTrue(save.waitForExistence(timeout: 3))
        scrollSheetDownTo(save)
        save.doubleTap()

        let kpiRemaining = app.descendants(matching: .any)["splitDetail_kpi_remaining"]
        XCTAssertTrue(
            waitForPredicate(NSPredicate(format: "label CONTAINS '15,00'"), on: kpiRemaining, timeout: 5),
            "Credito atteso 15,00 (un solo incasso da 5): \(kpiRemaining.label)"
        )
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'splitDetail_payment_'"))
        _ = scrollDetailTo(rows.firstMatch)
        XCTAssertEqual(rows.count, 1, "Doppio tocco: atteso un solo incasso")
    }

    func testDeletionFlowsReimbursementAndBothExpenseChoices() throws {
        // --- A. Caso 13: elimina rimborso da Movimenti -> credito si riapre ---
        let expA = uniqueName("CenaReimb")
        createEqualSplitExpense(name: expA, amount: "60", people: ["Marco"])
        // Apri dettaglio e registra incasso 30 da Marco
        let rowA = scrollToTransactionRow(named: expA)
        XCTAssertTrue(rowA.waitForExistence(timeout: 5))
        rowA.tap()
        XCTAssertTrue(app.buttons["btn_splitDetail_recordPayment_0"].waitForExistence(timeout: 5))
        app.buttons["btn_splitDetail_recordPayment_0"].tap()
        let savePayA = app.buttons["btn_saveSplitPayment"]
        scrollSheetDownTo(savePayA)
        savePayA.tap()
        XCTAssertTrue(waitForPredicate(NSPredicate(format: "label CONTAINS 'Saldato'"), on: app.descendants(matching: .any)["splitDetail_statusBadge"], timeout: 5))
        navigateBack()

        // Elimina la riga del rimborso da Movimenti -> dialogo caso 13
        let reimbPrefix = "Rimborso · \(expA)"
        swipeDeleteWithoutAssumingImmediateRemoval(namedPrefix: reimbPrefix)
        let confirmReimb = app.buttons["btn_splitDelete_confirmReimbursement"].firstMatch
        XCTAssertTrue(confirmReimb.waitForExistence(timeout: 5), "Dialogo conferma caso 13 non apparso")
        confirmReimb.tap()

        // Riapri dettaglio: credito tornato a 30,00
        let rowAAgain = scrollToTransactionRow(named: expA)
        XCTAssertTrue(rowAAgain.waitForExistence(timeout: 5))
        rowAAgain.tap()
        XCTAssertTrue(
            waitForPredicate(NSPredicate(format: "label CONTAINS '30,00'"), on: app.descendants(matching: .any)["splitDetail_kpi_remaining"], timeout: 5),
            "Credito non riaperto a 30,00 dopo eliminazione rimborso"
        )
        // Registra di nuovo l'incasso per testare A9 scelta 1 ("Tieni i rimborsi come entrate normali")
        app.buttons["btn_splitDetail_recordPayment_0"].tap()
        scrollSheetDownTo(app.buttons["btn_saveSplitPayment"])
        app.buttons["btn_saveSplitPayment"].tap()
        XCTAssertTrue(waitForPredicate(NSPredicate(format: "label CONTAINS 'Saldato'"), on: app.descendants(matching: .any)["splitDetail_statusBadge"], timeout: 5))
        navigateBack()

        // --- B. A9 scelta 1: Elimina spesa tenendo i rimborsi ---
        swipeDeleteWithoutAssumingImmediateRemoval(namedPrefix: expA)
        let keepBtn = app.buttons["btn_splitDelete_keepReimbursements"].firstMatch
        XCTAssertTrue(keepBtn.waitForExistence(timeout: 5), "Dialogo A9 (tieni rimborsi) non apparso")
        keepBtn.tap()

        XCTAssertTrue(waitForDisappearance(of: transactionRow(named: expA), timeout: 5))
        let keptReimb = scrollToStaticText(beginningWith: reimbPrefix)
        XCTAssertTrue(keptReimb.waitForExistence(timeout: 5), "Il rimborso doveva restare come entrata normale")

        // --- C. A9 scelta 2: Elimina spesa eliminando anche i rimborsi ---
        let expB = uniqueName("CenaDelAll")
        createEqualSplitExpense(name: expB, amount: "40", people: ["Luca"])
        let rowB = scrollToTransactionRow(named: expB)
        XCTAssertTrue(rowB.waitForExistence(timeout: 5))
        rowB.tap()
        XCTAssertTrue(app.buttons["btn_splitDetail_recordPayment_0"].waitForExistence(timeout: 5))
        app.buttons["btn_splitDetail_recordPayment_0"].tap()
        scrollSheetDownTo(app.buttons["btn_saveSplitPayment"])
        app.buttons["btn_saveSplitPayment"].tap()
        XCTAssertTrue(waitForPredicate(NSPredicate(format: "label CONTAINS 'Saldato'"), on: app.descendants(matching: .any)["splitDetail_statusBadge"], timeout: 5))
        navigateBack()

        let reimbBPrefix = "Rimborso · \(expB)"
        XCTAssertTrue(scrollToStaticText(beginningWith: reimbBPrefix).waitForExistence(timeout: 5))

        swipeDeleteWithoutAssumingImmediateRemoval(namedPrefix: expB)
        let delReimbsBtn = app.buttons["btn_splitDelete_deleteReimbursements"].firstMatch
        XCTAssertTrue(delReimbsBtn.waitForExistence(timeout: 5), "Dialogo A9 (elimina rimborsi) non apparso")
        delReimbsBtn.tap()

        XCTAssertTrue(waitForDisappearance(of: transactionRow(named: expB), timeout: 5))
        let removedReimbB = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", reimbBPrefix)).firstMatch
        XCTAssertTrue(waitForDisappearance(of: removedReimbB, timeout: 5), "Il rimborso collegato doveva essere eliminato")
    }

    // MARK: - Cases 14 & 16: Edit Linked Reimbursement Banner, Locked Type & Unlink

    func testEditLinkedReimbursementBannerLockAndUnlink() throws {
        let expenseName = uniqueName("CenaLink")
        createEqualSplitExpense(name: expenseName, amount: "80", people: ["Marco", "Anna"])

        let row = scrollToTransactionRow(named: expenseName)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()

        let recordBtn = app.buttons["btn_splitDetail_recordPayment_0"]
        XCTAssertTrue(recordBtn.waitForExistence(timeout: 5))
        recordBtn.tap()
        let savePaymentBtn = app.buttons["btn_saveSplitPayment"]
        XCTAssertTrue(savePaymentBtn.waitForExistence(timeout: 5))
        scrollSheetDownTo(savePaymentBtn)
        savePaymentBtn.tap()

        // Torna in Movimenti e apri in modifica l'entrata di rimborso dal menu contestuale (Caso 14)
        navigateBack()
        let reimbPrefix = "Rimborso · \(expenseName)"
        let reimbRow = scrollToStaticText(beginningWith: reimbPrefix)
        XCTAssertTrue(reimbRow.waitForExistence(timeout: 5), "Riga rimborso non trovata in Movimenti")
        reimbRow.press(forDuration: 1.0)
        let editMenuBtn = app.buttons["Modifica"].firstMatch
        XCTAssertTrue(editMenuBtn.waitForExistence(timeout: 5), "Voce Modifica del menu contestuale non apparsa")
        editMenuBtn.tap()

        // Caso 14: fascia «Rimborso collegato a «…»» visibile + selettore tipo bloccato su Entrata
        let banner = app.descendants(matching: .any)["split_linked_reimbursement_banner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 5), "Fascia rimborso collegato non visibile")
        let unlinkBtn = app.buttons["btn_unlink_reimbursement"]
        XCTAssertTrue(unlinkBtn.exists, "Pulsante Scollega non visibile")
        XCTAssertFalse(app.buttons["Uscita"].isEnabled, "Il selettore tipo deve essere bloccato su Entrata")
        XCTAssertFalse(app.buttons["Entrata"].isEnabled, "Il selettore tipo deve essere bloccato su Entrata")

        // Caso 16: tocca «Scollega» → fascia sparisce, selettore tipo si sblocca, il movimento resta entrata normale
        unlinkBtn.tap()
        XCTAssertTrue(waitForDisappearance(of: banner, timeout: 5), "La fascia doveva sparire dopo Scollega")
        XCTAssertTrue(app.buttons["Uscita"].isEnabled, "Il selettore tipo doveva sbloccarsi dopo Scollega")
        app.buttons["btn_cancelAddTransaction"].tap()

        // Il movimento di entrata esiste ancora come entrata normale e il credito sulla spesa è tornato a 53,32
        XCTAssertTrue(scrollToStaticText(beginningWith: reimbPrefix).waitForExistence(timeout: 5), "Il movimento di entrata deve restare dopo Scollega")
        let expenseRow = scrollToTransactionRow(named: expenseName)
        XCTAssertTrue(expenseRow.waitForExistence(timeout: 5))
        expenseRow.tap()
        let kpiRemaining = app.descendants(matching: .any)["splitDetail_kpi_remaining"]
        XCTAssertTrue(kpiRemaining.waitForExistence(timeout: 5))
        XCTAssertTrue(kpiRemaining.label.contains("53,32"), "Dopo Scollega il credito deve tornare a 53,32: \(kpiRemaining.label)")
    }

    // MARK: - Screenshot Capture Suite (Mockups 04–08 in Light, Dark, and German AX-XL)

    /// Cattura schermate 04–08 con i dati coerenti dei mockup S-80m (Cena pizzeria 80/3, Marco 30 con eccedenza 3,34).
    /// Il tema scuro si attiva da terminale con `xcrun simctl ui <id> appearance dark` prima di lanciare questo test.
    func testCaptureMockupScreenshotsCurrentAppearance() throws {
        let suffix = ProcessInfo.processInfo.environment["S80J_SHOT_SUFFIX"] ?? "light"
        captureCoreScreens(suffix: suffix)
    }

    func testCaptureGermanAccessibilityXLScreenshots() throws {
        app.terminate()
        app = XCUIApplication()
        app.launchArguments = [
            "--uitesting",
            "-AppleLanguages", "(de)",
            "-AppleLocale", "de_DE",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"
        ]
        app.launch()
        captureCoreScreens(suffix: "de-xl", isGerman: true)
    }

    // MARK: - Helpers

    private func captureCoreScreens(suffix: String, isGerman: Bool = false) {
        // 1. Crea Cena pizzeria 80/3 (Marco, Anna)
        createEqualSplitExpense(name: "Cena pizzeria", amount: "80", people: ["Marco", "Anna"], isGerman: isGerman)

        // 2. Apri dettaglio da Movimenti e apri foglio incasso con eccedenza 30,00 -> screenshot 08
        let cenaRow = scrollToTransactionRow(named: "Cena pizzeria")
        XCTAssertTrue(cenaRow.waitForExistence(timeout: 5))
        cenaRow.tap()
        let recordMarco = scrollDetailTo(app.buttons["btn_splitDetail_recordPayment_0"])
        XCTAssertTrue(recordMarco.waitForExistence(timeout: 5))
        recordMarco.tap()

        let amtField = app.textFields["tf_splitPayment_amount"]
        XCTAssertTrue(amtField.waitForExistence(timeout: 5))
        replaceText(in: amtField, with: "30")
        dismissKeyboardIfPresent()
        XCTAssertTrue(app.descendants(matching: .any)["splitPayment_excessWarning"].waitForExistence(timeout: 5))
        attachScreenshot("08-foglio-incasso-\(suffix)")

        // Salva incasso Marco 30,00 -> torna al dettaglio -> screenshot 07
        let savePay = app.buttons["btn_saveSplitPayment"]
        scrollSheetDownTo(savePay)
        savePay.tap()
        XCTAssertTrue(app.descendants(matching: .any)["splitDetail_kpi_remaining"].waitForExistence(timeout: 5))
        attachScreenshot("07-dettaglio-credito-\(suffix)")
        navigateBack()

        // 3. Crea una seconda spesa divisa saldata e una archiviata per mostrare tutti gli stati in Movimenti (mockup 04)
        createEqualSplitExpense(name: "Biglietti treno", amount: "60", people: ["Luca", "Sara"], isGerman: isGerman)
        let trenoRow = scrollToTransactionRow(named: "Biglietti treno")
        XCTAssertTrue(trenoRow.waitForExistence(timeout: 5))
        trenoRow.tap()
        let settleAll = scrollDetailTo(app.buttons["btn_splitDetail_settleAll"])
        XCTAssertTrue(settleAll.waitForExistence(timeout: 5))
        settleAll.tap()
        navigateBack()

        createEqualSplitExpense(name: "Spesa grigliata", amount: "45", people: ["Paolo"], isGerman: isGerman)
        let grigliataRow = scrollToTransactionRow(named: "Spesa grigliata")
        XCTAssertTrue(grigliataRow.waitForExistence(timeout: 5))
        grigliataRow.tap()
        let archiveAll = scrollDetailTo(app.buttons["btn_splitDetail_archive"])
        XCTAssertTrue(archiveAll.waitForExistence(timeout: 5))
        archiveAll.tap()
        navigateBack()

        // Screenshot 04: Movimenti con righe aperta + rimborso + saldata + archiviata
        XCTAssertTrue(scrollToTransactionRow(named: "Spesa grigliata").waitForExistence(timeout: 5))
        attachScreenshot("04-movimenti-righe-\(suffix)")

        // 4. Home chiusa (05) e Home aperta (06)
        goToTab("Home")
        let openCardToggle = scrollToElement(app.buttons["home_openCreditsCard_toggle"], maxSwipes: 12)
        XCTAssertTrue(openCardToggle.waitForExistence(timeout: 5))
        // Assicura stato chiuso per screenshot 05
        let expandedValue = isGerman ? "Offen" : "Aperto"
        if (openCardToggle.value as? String) == expandedValue {
            openCardToggle.tap()
        }
        attachScreenshot("05-home-chiusa-\(suffix)")

        openCardToggle.tap()
        let seeAllBtn = scrollToElement(app.buttons["home_openCredits_seeAll"], maxSwipes: 10)
        XCTAssertTrue(seeAllBtn.waitForExistence(timeout: 5))
        attachScreenshot("06-home-aperta-\(suffix)")
    }

    private func createEqualSplitExpense(name: String, amount: String, people: [String], isGerman: Bool = false) {
        goToTab("Movimenti")
        if !isGerman {
            openTransactionsSection("Tutti")
            clearTransactionFilters()
        }
        tapFAB(menuItem: "fabMenu_addTransaction")
        enterTransactionField("tf_amount", text: amount)
        enterTransactionField("tf_name", text: name)
        app.buttons["split_type_split"].tap()

        // Default con includeMe = 3 persone (Tu + 2 altri). Adatta il numero di altri partecipanti.
        let targetOthers = people.count
        var currentOthers = 2
        while currentOthers < targetOthers {
            let inc = app.buttons["split_people_increment"]
            scrollSheetDownTo(inc)
            XCTAssertTrue(inc.waitForExistence(timeout: 3))
            inc.tap()
            currentOthers += 1
        }
        while currentOthers > targetOthers {
            let dec = app.buttons["split_people_decrement"]
            scrollSheetDownTo(dec)
            XCTAssertTrue(dec.waitForExistence(timeout: 3))
            dec.tap()
            currentOthers -= 1
        }

        for (index, personName) in people.enumerated() {
            let field = app.textFields["tf_split_person_\(index)"]
            scrollSheetDownTo(field)
            XCTAssertTrue(field.waitForExistence(timeout: 5), "Campo partecipante \(index) non trovato")
            replaceText(in: field, with: personName)
            field.typeText("\n")
        }
        dismissKeyboardIfPresent()
        saveTransactionForm()
    }

    private func replaceText(in field: XCUIElement, with value: String) {
        let focused = NSPredicate(format: "hasKeyboardFocus == true")
        for _ in 0..<3 {
            field.tap()
            if XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: focused, object: field)], timeout: 2) == .completed { break }
        }
        field.typeKey("a", modifierFlags: .command)
        field.typeText(value)
    }

    private func dismissKeyboardIfPresent() {
        let keyboard = app.keyboards.firstMatch
        guard keyboard.exists, app.frame.intersects(keyboard.frame) else { return }
        let done = keyboard.buttons.matching(NSPredicate(format: "identifier == 'Done' OR label == 'Fine' OR label == 'Fertig'")).firstMatch
        if done.exists && app.frame.intersects(done.frame) {
            done.tap()
            return
        }
        let toolbarDone = app.toolbars.buttons.matching(NSPredicate(format: "label == 'Fine' OR label == 'Done' OR label == 'Fertig'")).firstMatch
        if toolbarDone.exists && app.frame.intersects(toolbarDone.frame) {
            toolbarDone.tap()
            return
        }
        let anyDone = app.buttons.matching(NSPredicate(format: "label == 'Fine' OR label == 'Fertig'")).firstMatch
        if anyDone.exists && app.frame.intersects(anyDone.frame) && anyDone.isHittable {
            anyDone.tap()
        }
    }

    /// Primo importo in formato italiano («1.234,56») dentro un'etichetta di accessibilità.
    private func firstItalianAmount(in label: String) -> Decimal? {
        guard let range = label.range(of: #"\d{1,3}(\.\d{3})*,\d{2}"#, options: .regularExpression) else { return nil }
        let normalized = label[range].replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
        return Decimal(string: normalized)
    }

    private func italianAmount(_ value: Decimal) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter.string(from: value as NSDecimalNumber) ?? "\(value)"
    }

    private func scrollToElement(_ element: XCUIElement, maxSwipes: Int = 6) -> XCUIElement {
        for _ in 0..<maxSwipes {
            if element.exists && element.isHittable { return element }
            app.swipeUp()
        }
        return element
    }

    private func scrollDetailTo(_ element: XCUIElement, maxSwipes: Int = 6) -> XCUIElement {
        let list = app.tables["split_detail_list"].exists ? app.tables["split_detail_list"] : app.collectionViews["split_detail_list"]
        for _ in 0..<maxSwipes {
            if element.exists && element.isHittable { return element }
            if list.exists { list.swipeUp() } else { app.swipeUp() }
        }
        return element
    }

    private func scrollDetailToTop(swipes: Int = 4) {
        let list = app.tables["split_detail_list"].exists ? app.tables["split_detail_list"] : app.collectionViews["split_detail_list"]
        for _ in 0..<swipes {
            if list.exists { list.swipeDown() } else { app.swipeDown() }
        }
    }

    private func scrollSheetDownTo(_ element: XCUIElement, maxSwipes: Int = 10) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        for _ in 0..<maxSwipes {
            if element.exists && element.isHittable { return }
            start.press(forDuration: 0.05, thenDragTo: end)
        }
    }

    private func swipeDeleteWithoutAssumingImmediateRemoval(namedPrefix prefix: String) {
        let deleteButton = app.buttons["btn_deleteTransaction"]
        let target = scrollToStaticText(beginningWith: prefix)
        for _ in 0..<6 {
            XCTAssertTrue(target.waitForExistence(timeout: 5), "Riga \(prefix) non trovata")
            target.swipeLeft()
            if deleteButton.waitForExistence(timeout: 1.5) { break }
        }
        XCTAssertTrue(deleteButton.exists, "Bottone elimina non apparso per \(prefix)")
        deleteButton.tap()
    }

    private func waitForPredicate(_ predicate: NSPredicate, on element: XCUIElement, timeout: TimeInterval) -> Bool {
        XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: timeout) == .completed
    }

    private func waitForDisappearance(of element: XCUIElement, timeout: TimeInterval) -> Bool {
        waitForPredicate(NSPredicate(format: "exists == false"), on: element, timeout: timeout)
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
