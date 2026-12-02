import XCTest

/// S-80k: filtro «Da rimborsare», riepilogo «Per persona», «Segna come da rimborsare» e schermate 04/06/09/10.
/// Dati demo (`--uitesting`): una cena divisa aperta (Anna deve 26,66 €) e un regalo saldato.
@MainActor
final class SplitFilterPeopleUITests: MoneyTrackerUITestCase {

    // MARK: - Filtro dalla Home («Vedi tutti») e segmenti

    func testHomeSeeAllOpensReimbursementFilterWithSegments() throws {
        openHomeCreditsCard()
        let seeAll = scrollToElement(app.buttons["home_openCredits_seeAll"], maxSwipes: 10)
        XCTAssertTrue(seeAll.waitForExistence(timeout: 5), "«Vedi tutti» della card Da recuperare non trovato")
        seeAll.tap()

        // Movimenti con il chip «Da rimborsare» già attivo e segmento Aperti predefinito.
        let chip = app.buttons["txFilterBlock_Da rimborsare"]
        XCTAssertTrue(chip.waitForExistence(timeout: 5), "Chip Da rimborsare non visibile")
        XCTAssertTrue(chip.isSelected, "Il chip Da rimborsare deve essere attivo arrivando da Home")
        let openSegment = app.buttons["splitFilter_segment_open"]
        XCTAssertTrue(openSegment.waitForExistence(timeout: 5))
        XCTAssertTrue(openSegment.isSelected)

        let total = app.descendants(matching: .any)["splitFilter_total"]
        XCTAssertTrue(total.waitForExistence(timeout: 5), "Barra Da recuperare non visibile")
        XCTAssertTrue(total.label.contains("26,66"), "Totale filtro atteso 26,66: \(total.label)")
        XCTAssertGreaterThan(filterRows().count, 0, "Nessuna spesa divisa aperta nel filtro")

        // Saldati: il regalo demo; Archiviati: vuoto.
        app.buttons["splitFilter_segment_settled"].tap()
        XCTAssertTrue(app.buttons["splitFilter_segment_settled"].isSelected)
        XCTAssertTrue(filterRows().firstMatch.waitForExistence(timeout: 5), "Nessun credito saldato nel filtro")
        XCTAssertFalse(app.descendants(matching: .any)["splitFilter_total"].exists, "La barra totale vale solo per gli Aperti")

        app.buttons["splitFilter_segment_archived"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Nessun credito archiviato'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(filterRows().count, 0)

        // Tocco su una riga: apre il dettaglio credito.
        app.buttons["splitFilter_segment_open"].tap()
        let firstRow = filterRows().firstMatch
        XCTAssertTrue(firstRow.waitForExistence(timeout: 5))
        firstRow.tap()
        XCTAssertTrue(app.staticTexts["splitDetail_expenseName"].waitForExistence(timeout: 5), "Dettaglio credito non aperto")
        navigateBack()

        // «Tutti» riporta la lista normale.
        openTransactionsSection("Tutti")
        XCTAssertFalse(app.buttons["splitFilter_segment_open"].exists)
    }

    // MARK: - Per persona (da Movimenti e da Home)

    func testPerPersonSummaryFromFilterAndHome() throws {
        goToTab("Movimenti")
        openTransactionsSection("Da rimborsare")
        let perPerson = app.buttons["splitFilter_perPerson"]
        XCTAssertTrue(perPerson.waitForExistence(timeout: 5), "Pulsante Per persona del filtro non trovato")
        perPerson.tap()

        let total = app.descendants(matching: .any)["splitPeople_total"]
        XCTAssertTrue(total.waitForExistence(timeout: 5), "Riepilogo per persona non aperto")
        XCTAssertTrue(total.label.contains("26,66"), "Totale per persona atteso 26,66: \(total.label)")

        let anna = app.buttons["splitPeople_person_Anna"]
        XCTAssertTrue(anna.waitForExistence(timeout: 5), "Anna non raggruppata nel riepilogo")
        XCTAssertTrue(anna.label.contains("26,66"), "Anna deve 26,66: \(anna.label)")
        XCTAssertFalse(app.buttons["splitPeople_person_Marco"].exists, "Marco ha già pagato: non deve comparire")

        let share = app.buttons["btn_splitPeople_share_Anna"]
        XCTAssertTrue(share.exists, "Pulsante condividi promemoria non trovato")
        let preview = app.descendants(matching: .any)["splitPeople_preview"]
        XCTAssertTrue(preview.exists)
        XCTAssertTrue(preview.label.contains("Anna"), "Anteprima promemoria senza nome: \(preview.label)")

        // Condivisione: si apre il foglio di sistema.
        share.tap()
        let shareSheet = app.otherElements["ActivityListView"]
        let closeButton = app.buttons.matching(NSPredicate(format: "label == 'Chiudi' OR label == 'Close'")).firstMatch
        XCTAssertTrue(shareSheet.waitForExistence(timeout: 5) || closeButton.waitForExistence(timeout: 2), "Foglio di condivisione non aperto")
        if closeButton.exists { closeButton.tap() } else { app.swipeDown() }

        // Elenco spese di Anna (già espansa) → dettaglio.
        let item = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'splitPeople_item_'")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "Spese di Anna non visibili")
        item.tap()
        XCTAssertTrue(app.staticTexts["splitDetail_expenseName"].waitForExistence(timeout: 5))
        navigateBack()
        navigateBack()

        // Dalla Home.
        openHomeCreditsCard()
        let homePerPerson = scrollToElement(app.buttons["home_openCredits_perPerson"], maxSwipes: 10)
        XCTAssertTrue(homePerPerson.waitForExistence(timeout: 5), "Per persona della Home non trovato")
        homePerPerson.tap()
        XCTAssertTrue(app.descendants(matching: .any)["splitPeople_total"].waitForExistence(timeout: 5))
    }

    // MARK: - «Segna come da rimborsare»

    func testMarkExistingExpenseForReimbursement() throws {
        let name = uniqueName("Pizza")
        createExpense(name: name, amount: "30")

        let row = scrollToTransactionRow(named: name)
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Spesa appena creata non trovata")
        let mark = openContextMenuItem("Segna come da rimborsare", on: row)
        XCTAssertTrue(mark.exists && mark.isHittable, "Voce «Segna come da rimborsare» assente nel menu")
        mark.tap()

        XCTAssertTrue(app.descendants(matching: .any)["markReimbursement_sheet"].waitForExistence(timeout: 5))
        let receivable = app.descendants(matching: .any)["split_receivable_amount"]
        XCTAssertTrue(receivable.waitForExistence(timeout: 5))
        XCTAssertTrue(receivable.label.contains("20,00"), "30 in 3 parti: da ricevere 20,00, trovato \(receivable.label)")

        for (index, person) in ["Giulia", "Pietro"].enumerated() {
            let field = app.textFields["tf_split_person_\(index)"]
            scrollSheetDownTo(field)
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            replaceText(in: field, with: person)
        }
        dismissKeyboardIfPresent()
        let save = app.buttons["btn_saveMarkReimbursement"]
        scrollSheetDownTo(save)
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(waitForDisappearance(of: app.descendants(matching: .any)["markReimbursement_sheet"], timeout: 5))

        // La riga diventa una spesa divisa e la voce non compare più.
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '10,00'")).firstMatch.waitForExistence(timeout: 5),
                      "Tua quota 10,00 non visibile dopo la divisione")
        transactionRow(named: name).press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Modifica"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Segna come da rimborsare"].exists, "Una spesa già divisa non si segna di nuovo")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()

        // Compare nel filtro, il totale include i 20,00 (26,66 + 20,00 = 46,66).
        openTransactionsSection("Da rimborsare")
        XCTAssertTrue(app.descendants(matching: .any)["splitFilter_row_\(name)"].waitForExistence(timeout: 5), "Nuova spesa divisa assente dal filtro")
        let total = app.descendants(matching: .any)["splitFilter_total"]
        XCTAssertTrue(total.label.contains("46,66"), "Totale atteso 46,66: \(total.label)")
    }

    func testMarkForReimbursementNotOfferedOnIncome() throws {
        goToTab("Movimenti")
        openTransactionsSection("Entrate")
        // Entrata singola (non ricorrente): il menu mostra «Modifica» ma non «Segna come da rimborsare».
        let firstIncome = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Rimborso cena'")).firstMatch
        XCTAssertTrue(firstIncome.waitForExistence(timeout: 5))
        firstIncome.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Modifica"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Segna come da rimborsare"].exists, "Le entrate non si possono dividere")
    }

    // MARK: - Schermate 04 · 06 · 09 · 10 (chiaro/scuro da simctl, tedesco AX-XL)

    func testCaptureS80kScreenshotsCurrentAppearance() throws {
        let suffix = ProcessInfo.processInfo.environment["S80K_SHOT_SUFFIX"] ?? "light"
        captureScreens(suffix: suffix, isGerman: false)
    }

    func testCaptureS80kGermanAccessibilityXLScreenshots() throws {
        app.terminate()
        app = XCUIApplication()
        app.launchArguments = [
            "--uitesting",
            "-AppleLanguages", "(de)",
            "-AppleLocale", "de_DE",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"
        ]
        app.launch()
        captureScreens(suffix: "de-xl", isGerman: true)
    }

    private func captureScreens(suffix: String, isGerman: Bool) {
        // Dati come nei mockup: Anna su due spese, una persona senza nome.
        createSplitExpense(name: "Biglietti concerto", amount: "40", people: ["Anna"], isGerman: isGerman)
        createSplitExpense(name: "Spesa supermercato", amount: "30", people: [""], isGerman: isGerman)

        // 04: Movimenti con il chip «Da rimborsare».
        goToTab("Movimenti")
        openTransactionsSection("Tutti")
        XCTAssertTrue(app.buttons["txFilterBlock_Da rimborsare"].waitForExistence(timeout: 5))
        attachScreenshot("04-movimenti-chip-\(suffix)")

        // 06: Home con card aperta, «Per persona» e «Vedi tutti».
        openHomeCreditsCard(isGerman: isGerman)
        let seeAll = scrollToElement(app.buttons["home_openCredits_seeAll"], maxSwipes: 12)
        XCTAssertTrue(seeAll.waitForExistence(timeout: 5))
        attachScreenshot("06-home-aperta-\(suffix)")

        // 10: «Vedi tutti» apre Movimenti col filtro attivo (il chip si porta in vista da solo).
        seeAll.tap()
        XCTAssertTrue(app.descendants(matching: .any)["splitFilter_banner"].waitForExistence(timeout: 5))
        attachScreenshot("10-filtro-da-rimborsare-\(suffix)")

        // 09: per persona.
        let perPerson = scrollToElement(app.buttons["splitFilter_perPerson"])
        perPerson.tap()
        XCTAssertTrue(app.descendants(matching: .any)["splitPeople_total"].waitForExistence(timeout: 5))
        attachScreenshot("09-riepilogo-persona-\(suffix)")
        app.swipeUp()
        attachScreenshot("09-riepilogo-persona-fondo-\(suffix)")
        navigateBack()
    }

    // MARK: - Helpers

    private func filterRows() -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'splitFilter_row_'"))
    }

    private func openHomeCreditsCard(isGerman: Bool = false) {
        goToTab("Home")
        let toggle = scrollToElement(app.buttons["home_openCreditsCard_toggle"], maxSwipes: 12)
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "Card Da recuperare non trovata in Home")
        let expandedValue = isGerman ? "Offen" : "Aperto"
        if (toggle.value as? String) != expandedValue {
            toggle.tap()
        }
    }

    private func createExpense(name: String, amount: String) {
        goToTab("Movimenti")
        openTransactionsSection("Tutti")
        clearTransactionFilters()
        tapFAB(menuItem: "fabMenu_addTransaction")
        enterTransactionField("tf_amount", text: amount)
        enterTransactionField("tf_name", text: name)
        saveTransactionForm()
    }

    private func createSplitExpense(name: String, amount: String, people: [String], isGerman: Bool) {
        goToTab("Movimenti")
        if !isGerman {
            openTransactionsSection("Tutti")
            clearTransactionFilters()
        }
        tapFAB(menuItem: "fabMenu_addTransaction")
        enterTransactionField("tf_amount", text: amount)
        enterTransactionField("tf_name", text: name)
        app.buttons["split_type_split"].tap()

        var currentOthers = 2
        while currentOthers > people.count {
            let dec = app.buttons["split_people_decrement"]
            scrollSheetDownTo(dec)
            XCTAssertTrue(dec.waitForExistence(timeout: 3))
            dec.tap()
            currentOthers -= 1
        }
        for (index, person) in people.enumerated() where !person.isEmpty {
            let field = app.textFields["tf_split_person_\(index)"]
            scrollSheetDownTo(field)
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            replaceText(in: field, with: person)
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
        if keyboard.exists && app.frame.intersects(keyboard.frame) {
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
                return
            }
        }
        let focusedField = app.textFields.matching(NSPredicate(format: "hasKeyboardFocus == true")).firstMatch
        if focusedField.exists {
            focusedField.typeText("\n")
        }
    }

    private func scrollToElement(_ element: XCUIElement, maxSwipes: Int = 6) -> XCUIElement {
        for _ in 0..<maxSwipes {
            if element.exists && element.isHittable { return element }
            app.swipeUp()
        }
        return element
    }

    private func scrollSheetDownTo(_ element: XCUIElement, maxSwipes: Int = 5) {
        for _ in 0..<maxSwipes {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
    }

    /// Apre il menu a pressione lunga di `row` e attende la voce `title` (S-80j3: il menu a volte
    /// non si apre al primo colpo se la riga è ancora in animazione dopo la chiusura del foglio).
    /// Se la voce non compare chiude il menu eventualmente aperto e riprova; la verifica resta al chiamante.
    private func openContextMenuItem(_ title: String, on row: XCUIElement, attempts: Int = 3) -> XCUIElement {
        let item = app.buttons[title]
        for attempt in 1...attempts {
            let hittable = NSPredicate(format: "exists == true AND hittable == true")
            _ = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: hittable, object: row)], timeout: 5)
            row.press(forDuration: 1.2)
            if item.waitForExistence(timeout: 5) {
                _ = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: hittable, object: item)], timeout: 3)
                return item
            }
            if attempt < attempts {
                // Menu aperto senza la voce o pressione non riconosciuta: tocco fuori e riprovo.
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
            }
        }
        return item
    }

    private func waitForDisappearance(of element: XCUIElement, timeout: TimeInterval) -> Bool {
        XCTWaiter.wait(
            for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)],
            timeout: timeout
        ) == .completed
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
