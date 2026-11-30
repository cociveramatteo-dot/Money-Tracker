import XCTest

@MainActor
final class GermanAccessibilityUITests: MoneyTrackerUITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func attach(_ name: String) {
        Thread.sleep(forTimeInterval: 0.6)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func scrollTo(_ element: XCUIElement, in container: XCUIElement, maxSwipes: Int = 10) {
        for _ in 0..<maxSwipes {
            if element.exists && element.isHittable { break }
            container.swipeUp()
        }
    }

    func testGermanAXXLVerificationScreens() throws {
        let appearance = XCUIDevice.shared.appearance == .dark ? "dark" : "light"
        let sizeCategory = ProcessInfo.processInfo.environment["S80_SIZE_CATEGORY"]
            ?? "UICTContentSizeCategoryAccessibilityXL"

        app = XCUIApplication()
        app.launchArguments = [
            "--uitesting",
            "-AppleLanguages", "(de)",
            "-AppleLocale", "de_DE",
            "-UIPreferredContentSizeCategoryName", sizeCategory,
        ]
        app.launch()

        // 1. Home top + bottom tab bar
        let homeTab = app.buttons["tab_home"]
        XCTAssertTrue(homeTab.waitForExistence(timeout: 8))
        for id in ["tab_home", "tab_movimenti", "tab_statistiche", "tab_pianifica", "tab_conti"] {
            let tab = app.buttons[id]
            XCTAssertTrue(tab.exists, "Tab \(id) missing")
            XCTAssertTrue(tab.isHittable, "Tab \(id) not hittable")
        }
        attach("01-home-top-\(appearance)")

        // 2. Home with open credits card expanded (pill "Pro Kopf" clearly above floating tab bar)
        let toggle = app.buttons["home_openCreditsCard_toggle"]
        scrollTo(toggle, in: app, maxSwipes: 10)
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "Open credits toggle not found")
        let perPerson = app.buttons["home_openCredits_perPerson"]
        if !perPerson.exists {
            toggle.tap()
        }
        scrollTo(perPerson, in: app, maxSwipes: 6)
        // Ensure the pill sits comfortably above the floating tab bar.
        let tabBarTop = homeTab.frame.minY
        for _ in 0..<4 {
            if perPerson.frame.maxY < tabBarTop - 24 { break }
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.40)))
        }
        XCTAssertTrue(perPerson.waitForExistence(timeout: 5), "Per person pill not found")
        attach("02-home-open-credits-\(appearance)")

        // 3. Split detail summary card ("Offen", "Dein Anteil")
        let firstCreditRow = app.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH 'home_openCreditRow_'"))
            .firstMatch
        for _ in 0..<6 {
            if firstCreditRow.exists && firstCreditRow.isHittable && firstCreditRow.frame.minY > 120 { break }
            app.swipeDown()
        }
        XCTAssertTrue(firstCreditRow.waitForExistence(timeout: 5), "Open credit row not found")
        firstCreditRow.tap()
        XCTAssertTrue(app.staticTexts["splitDetail_expenseName"].waitForExistence(timeout: 5), "Split detail did not open")
        attach("03-split-detail-\(appearance)")

        // 3b. Open AddSplitPaymentSheet to verify German split_payment_context_subtitle ("geteilt durch")
        let recordBtn = app.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH 'btn_splitDetail_recordPayment_'"))
            .firstMatch
        scrollTo(recordBtn, in: app, maxSwipes: 8)
        if recordBtn.exists && recordBtn.isHittable {
            recordBtn.tap()
            Thread.sleep(forTimeInterval: 0.6)
            attach("06-split-payment-sheet-\(appearance)")
            let cancelPayment = app.buttons["btn_cancelSplitPayment"]
            if cancelPayment.exists {
                cancelPayment.tap()
            } else {
                let navCancel = app.navigationBars.buttons.element(boundBy: 0)
                if navCancel.exists { navCancel.tap() }
            }
            Thread.sleep(forTimeInterval: 0.4)
        }

        // Navigate back to Home
        let backBtn = app.navigationBars.buttons.element(boundBy: 0)
        if backBtn.exists { backBtn.tap() }
        XCTAssertTrue(app.buttons["fabButton"].waitForExistence(timeout: 5))

        // 4. New transaction form ("Neue Buchung") + Split editor ("Serie", "OFFEN", "Dein Anteil")
        tapFAB(menuItem: "fabMenu_addTransaction")
        XCTAssertTrue(app.buttons["btn_cancelAddTransaction"].waitForExistence(timeout: 5))
        attach("04-form-new-tx-\(appearance)")

        enterTransactionField("tf_amount", text: "80")
        let formScroll = app.scrollViews["transaction_form_scroll"]
        let scrollContainer: XCUIElement = formScroll.exists ? formScroll : app!
        // Dismiss keyboard by dragging gently down or tapping a non-input header
        app.navigationBars.firstMatch.tap()
        let splitTypeBtn = app.buttons["split_type_split"]
        scrollTo(splitTypeBtn, in: scrollContainer, maxSwipes: 10)
        XCTAssertTrue(splitTypeBtn.waitForExistence(timeout: 5), "Split type selector not found")
        splitTypeBtn.tap()
        attach("05-form-split-editor-\(appearance)")
    }
}
