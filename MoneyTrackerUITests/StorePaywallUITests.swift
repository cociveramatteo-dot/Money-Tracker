import XCTest

/// S-92e · Test UI del paywall e del blocco sola lettura tramite `-StoreForceAccess` (solo DEBUG).
@MainActor
final class StorePaywallUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testExpiredReadOnlyBannerAndFabOpensPaywallInsteadOfAddSheet() {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-StoreForceAccess", "expired"]
        app.launch()

        // Banner "Sola lettura" visibile in Home
        let bannerCta = app.buttons["store_banner_readonly_cta"]
        let bannerText = app.staticTexts["Sola lettura"]
        XCTAssertTrue(
            bannerCta.waitForExistence(timeout: 8) || bannerText.waitForExistence(timeout: 2),
            "Il banner Sola lettura deve essere visibile in stato expired. Hierarchy: \(app.debugDescription.prefix(1200))"
        )

        // Tocca il pulsante CTA del banner per aprire il paywall P3
        if bannerCta.exists {
            bannerCta.tap()
        } else {
            app.buttons["Sblocca"].tap()
        }

        let paywall = app.otherElements["store_paywall_sheet"]
        let exportBtn = app.buttons["store_btn_exportData"]
        let notNowBtn = app.buttons["store_btn_notNow"]
        XCTAssertTrue(
            paywall.waitForExistence(timeout: 5) || exportBtn.waitForExistence(timeout: 3),
            "Il paywall P3 deve aprirsi in stato expired"
        )
        XCTAssertTrue(exportBtn.exists, "Il pulsante Esporta i miei dati deve restare visibile in P3")
        XCTAssertTrue(notNowBtn.exists, "Il pulsante Non ora deve essere visibile in P3")

        // Chiudi paywall e verifica che il FAB -> Spesa/Entrata riapra il paywall (non AddTransactionView)
        notNowBtn.tap()
        let fab = app.buttons["fabButton"]
        XCTAssertTrue(fab.waitForExistence(timeout: 5))
        fab.tap()

        let addTx = app.buttons["fabMenu_addTransaction"]
        if addTx.waitForExistence(timeout: 3) {
            addTx.tap()
            XCTAssertTrue(
                exportBtn.waitForExistence(timeout: 5) || app.buttons["store_btn_restore"].waitForExistence(timeout: 3),
                "Il tentativo di aggiunta in sola lettura deve aprire il paywall invece del modulo di scrittura"
            )
        }
    }
}
