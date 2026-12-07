import XCTest

final class AccountsSwipeUniformityUITests: MoneyTrackerUITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launchItalian(appearance: XCUIDevice.Appearance) {
        XCUIDevice.shared.appearance = appearance
        app.launchArguments = [
            "--uitesting",
            "-AppleLanguages", "(it)",
            "-AppleLocale", "it_IT",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
        ]
        app.launch()
    }

    @MainActor
    private func saveShot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func verifyAccountSwipe(appearance: XCUIDevice.Appearance, screenshotName: String, checkMovementsParity: Bool) {
        let previous = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = previous }
        launchItalian(appearance: appearance)

        goToTab("Conti")
        let accountRow = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'accountRow_'"))
            .firstMatch
        XCTAssertTrue(accountRow.waitForExistence(timeout: 5), "Riga conto non trovata")

        // 1) Swipe verso destra (leading): nessuna azione «Modifica» o «Elimina» nei Conti (uniforme a Movimenti).
        let leadStart = accountRow.coordinate(withNormalizedOffset: CGVector(dx: 0.20, dy: 0.5))
        let leadEnd = accountRow.coordinate(withNormalizedOffset: CGVector(dx: 0.78, dy: 0.5))
        leadStart.press(forDuration: 0.05, thenDragTo: leadEnd)
        XCTAssertFalse(app.buttons["Modifica"].waitForExistence(timeout: 0.8),
                       "Lo swipe verso destra nei Conti non deve esporre Modifica")
        XCTAssertFalse(app.buttons["btn_deleteAccount"].exists,
                       "Lo swipe verso destra nei Conti non deve esporre Elimina")

        // 2) Swipe verso sinistra (trailing): espone «Elimina» senza full swipe distruttivo.
        let trailStart = accountRow.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.5))
        let trailEnd = accountRow.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.5))
        trailStart.press(forDuration: 0.05, thenDragTo: trailEnd)

        let deleteButton = app.buttons["btn_deleteAccount"]
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 3),
                      "Lo swipe verso sinistra nei Conti deve esporre Elimina")
        saveShot(screenshotName)

        // 3) Toccare Elimina apre l'alert di conferma; Annulla lascia il conto intatto.
        deleteButton.tap()
        let cancelAlert = app.alerts.buttons["Annulla"]
        XCTAssertTrue(cancelAlert.waitForExistence(timeout: 3),
                      "L'eliminazione conto deve passare dall'alert di conferma")
        cancelAlert.tap()
        XCTAssertTrue(accountRow.waitForExistence(timeout: 3),
                      "Il conto deve restare presente dopo Annulla")

        if checkMovementsParity {
            // 4) Tap sulla riga apre Modifica conto (come nei Movimenti).
            accountRow.tap()
            XCTAssertTrue(app.staticTexts["Modifica conto"].waitForExistence(timeout: 3),
                          "Il tap su un conto deve aprire Modifica conto")
            let closeBtn = app.buttons["btn_cancelAddAccount"]
            if closeBtn.waitForExistence(timeout: 2) {
                closeBtn.tap()
            } else if app.buttons["Annulla"].firstMatch.waitForExistence(timeout: 1) {
                app.buttons["Annulla"].firstMatch.tap()
            }

            // 5) Parità direzione con Movimenti: swipe sinistra (trailing) espone btn_deleteTransaction.
            goToTab("Movimenti")
            let txRow = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH 'txRow_'"))
                .firstMatch
            XCTAssertTrue(txRow.waitForExistence(timeout: 5), "Riga movimento non trovata")
            let txStart = txRow.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.5))
            let txEnd = txRow.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.5))
            txStart.press(forDuration: 0.05, thenDragTo: txEnd)
            let txDeleteButton = app.buttons["btn_deleteTransaction"]
            XCTAssertTrue(txDeleteButton.waitForExistence(timeout: 3),
                          "Lo swipe verso sinistra nei Movimenti deve esporre Elimina sullo stesso lato dei Conti")
        }
    }

    @MainActor
    func testAccountsSwipeMatchesMovementsLight() {
        verifyAccountSwipe(appearance: .light, screenshotName: "s91u-accounts-swipe-light", checkMovementsParity: true)
    }

    @MainActor
    func testAccountsSwipeMatchesMovementsDark() {
        verifyAccountSwipe(appearance: .dark, screenshotName: "s91u-accounts-swipe-dark", checkMovementsParity: false)
    }
}
