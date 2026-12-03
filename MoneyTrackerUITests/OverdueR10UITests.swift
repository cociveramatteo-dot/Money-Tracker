import XCTest

final class OverdueR10UITests: MoneyTrackerUITestCase {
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
    private func pickPreviousMonthDay(_ day: Int = 15, localeIdentifier: String = "it_IT") {
        let picker = app.datePickers["picker_date"]
        for _ in 0..<4 {
            if picker.isHittable { break }
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)))
        }
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.tap()

        let prevCandidates = [
            "DatePicker.PreviousMonth",
            "Mostra il mese precedente", "Mese precedente", "Precedente", "Indietro",
            "Vorheriger Monat", "Vorherigen Monat anzeigen",
            "Previous Month",
        ]
        let prevBtn = app.buttons.matching(
            NSPredicate(format: "identifier IN %@ OR label IN %@", prevCandidates, prevCandidates)
        ).firstMatch
        XCTAssertTrue(prevBtn.waitForExistence(timeout: 3))
        prevBtn.tap()

        let cal = Calendar(identifier: .gregorian)
        let prevMonth = cal.date(byAdding: .month, value: -1, to: Date())!
        var comps = cal.dateComponents([.year, .month], from: prevMonth)
        comps.day = day
        let targetDate = cal.date(from: comps)!

        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: localeIdentifier)
        fmt.setLocalizedDateFormatFromTemplate("dMMMM")
        let dayMonthLabel = fmt.string(from: targetDate)

        let dayBtn = app.buttons.matching(
            NSPredicate(format: "label == %@ OR label CONTAINS[c] %@", "\(day)", dayMonthLabel)
        ).firstMatch
        XCTAssertTrue(dayBtn.waitForExistence(timeout: 5))
        dayBtn.tap()

        let dismissRegion = app.otherElements["PopoverDismissRegion"]
        if dismissRegion.exists {
            dismissRegion.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        } else if dayBtn.exists {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.15)).tap()
        }
    }

    @MainActor
    private func createOverdueFixedExpense(name: String, amount: String = "65", localeIdentifier: String = "it_IT") {
        tapFAB(menuItem: "fabMenu_addTransaction")
        enterTransactionField("tf_amount", text: amount)
        enterTransactionField("tf_name", text: name)

        let fixedSwitch = app.switches["toggle_isFixed"]
        for _ in 0..<4 {
            if fixedSwitch.isHittable { break }
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)))
        }
        XCTAssertTrue(fixedSwitch.waitForExistence(timeout: 5))
        if (fixedSwitch.value as? String) != "1" {
            fixedSwitch.tap()
        }
        let doneSwitch = app.switches["toggle_isDone"]
        if !doneSwitch.waitForExistence(timeout: 2), (fixedSwitch.value as? String) != "1" {
            fixedSwitch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(doneSwitch.waitForExistence(timeout: 5))
        if (doneSwitch.value as? String) == "1" {
            doneSwitch.tap()
        }

        pickPreviousMonthDay(15, localeIdentifier: localeIdentifier)

        let save = app.buttons["btn_saveTransaction"]
        for _ in 0..<5 {
            if save.isHittable { break }
            app.swipeUp()
        }
        saveTransactionForm()
    }

    @MainActor
    func testSettingsDelayAndRescheduleCalendarFlowIT() throws {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }
        launch(language: "it", locale: "it", size: "UICTContentSizeCategoryL", dark: false)

        // 1) Verifica opzione in Impostazioni
        let settingsBtn = app.buttons["Impostazioni"].firstMatch
        XCTAssertTrue(settingsBtn.waitForExistence(timeout: 8))
        settingsBtn.tap()

        let scroll = app.scrollViews.firstMatch
        let delayPicker = app.descendants(matching: .any).matching(identifier: "settings_overdueDelay").firstMatch
        for _ in 0..<8 {
            if delayPicker.exists && delayPicker.isHittable { break }
            scroll.swipeUp()
        }
        XCTAssertTrue(delayPicker.waitForExistence(timeout: 5), "Selettore soglia Da confermare non trovato in Impostazioni")
        saveShot("r10-settings-it")

        let closeSettings = app.buttons["btn_closeSettings"].firstMatch
        XCTAssertTrue(closeSettings.waitForExistence(timeout: 3))
        closeSettings.tap()

        // 2) Crea spesa fissa scaduta e verifica orologio Rimanda + spunta Conferma
        let name = "Affitto R10"
        createOverdueFixedExpense(name: name, amount: "650", localeIdentifier: "it_IT")

        let postponeHome = app.buttons["btn_postponeOverdue_\(name)"].firstMatch
        for _ in 0..<5 {
            if postponeHome.exists && postponeHome.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(postponeHome.waitForExistence(timeout: 5), "Pulsante Rimanda non visibile in Home")
        saveShot("r10-overdue-home-it")

        // 3) Tocca orologio -> alert Rimanda con Riprogramma ed Elimina
        postponeHome.tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "Alert Rimanda non apparso")
        saveShot("r10-postpone-alert-it")

        let rescheduleBtn = alert.buttons["btn_postponeReschedule"].firstMatch
        XCTAssertTrue(rescheduleBtn.waitForExistence(timeout: 3), "Tasto Riprogramma non trovato nell'alert")
        XCTAssertTrue(alert.buttons["btn_postponeDelete"].firstMatch.exists, "Tasto Elimina non trovato nell'alert")
        rescheduleBtn.tap()

        // 4) Calendario Riprogramma: Salva disabilitato finché non si sceglie una data valida
        let saveBtn = app.buttons["btn_rescheduleSave"].firstMatch
        XCTAssertTrue(saveBtn.waitForExistence(timeout: 5), "Sheet Riprogramma non aperto")
        XCTAssertFalse(saveBtn.isEnabled, "Salva deve essere disabilitato prima di selezionare una data")

        let nextMonthBtn = app.buttons["btn_rescheduleNextMonth"].firstMatch
        XCTAssertTrue(nextMonthBtn.waitForExistence(timeout: 3))
        nextMonthBtn.tap()

        let day15 = app.buttons["reschedule_day_15"].firstMatch
        XCTAssertTrue(day15.waitForExistence(timeout: 5), "Giorno 15 del mese prossimo non trovato")
        day15.tap()

        let dateText = app.descendants(matching: .any).matching(identifier: "reschedule_selectedDateText").firstMatch
        XCTAssertTrue(dateText.waitForExistence(timeout: 3))
        XCTAssertTrue(dateText.label.contains("15"), "La riga data deve contenere il giorno scelto: \(dateText.label)")
        XCTAssertTrue(saveBtn.isEnabled, "Salva deve abilitarsi dopo aver selezionato una data valida")
        saveShot("r10-reschedule-calendar-it")

        // 5) Salva: il movimento esce da «Da confermare»
        saveBtn.tap()
        XCTAssertTrue(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: postponeHome)], timeout: 5) == .completed,
            "Dopo la riprogrammazione il movimento deve sparire da Da confermare"
        )
    }

    @MainActor
    func testRescheduleDarkGermanXL() throws {
        let prev = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = prev }
        launch(language: "de", locale: "de_DE", size: "UICTContentSizeCategoryAccessibilityLarge", dark: true)

        let name = "Miete R10"
        createOverdueFixedExpense(name: name, amount: "720", localeIdentifier: "de_DE")

        let postponeHome = app.buttons["btn_postponeOverdue_\(name)"].firstMatch
        for _ in 0..<6 {
            if postponeHome.exists && postponeHome.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(postponeHome.waitForExistence(timeout: 5))
        saveShot("r10-overdue-de-dark-xl")

        postponeHome.tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["btn_postponeReschedule"].firstMatch.tap()

        let nextMonthBtn = app.buttons["btn_rescheduleNextMonth"].firstMatch
        XCTAssertTrue(nextMonthBtn.waitForExistence(timeout: 5))
        nextMonthBtn.tap()
        let day15 = app.buttons["reschedule_day_15"].firstMatch
        XCTAssertTrue(day15.waitForExistence(timeout: 5))
        day15.tap()
        saveShot("r10-reschedule-de-dark-xl")
    }
}
