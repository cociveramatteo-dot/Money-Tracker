import XCTest

@MainActor
final class HomeHeroCreditsNavigationUITests: XCTestCase {

    private func launchApp(
        includeInForecast: Bool = true,
        hideBalance: Bool = false,
        contentSize: String = "UICTContentSizeCategoryL"
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--uitesting",
            "-AppleLanguages", "(it)",
            "-AppleLocale", "it_IT",
            "-UIPreferredContentSizeCategoryName", contentSize,
            "-splits.includeInForecast", includeInForecast ? "YES" : "NO",
            "-hideBalance", hideBalance ? "YES" : "NO",
        ]
        app.launch()
        return app
    }

    func testHeroCreditsBadgeTapOpensMovementsReimbursementsOpen() {
        let app = launchApp(includeInForecast: true)
        let badge = app.buttons["home_openCredits"]
        XCTAssertTrue(badge.waitForExistence(timeout: 12), "Badge Da recuperare non trovato come pulsante")
        XCTAssertTrue(badge.label.contains("Da recuperare"))
        XCTAssertTrue(badge.label.contains("26,66"))

        badge.tap()

        let chip = app.buttons["txFilterBlock_Da rimborsare"]
        XCTAssertTrue(chip.waitForExistence(timeout: 5), "Chip Da rimborsare non visibile")
        XCTAssertTrue(chip.isSelected, "Il chip Da rimborsare deve essere attivo")
        let openSegment = app.buttons["splitFilter_segment_open"]
        XCTAssertTrue(openSegment.waitForExistence(timeout: 5))
        XCTAssertTrue(openSegment.isSelected, "Il segmento Aperti deve essere attivo")

        // Cambia segmento a Saldati, torna in Home e ritocca il badge: deve riaprire Aperti.
        app.buttons["splitFilter_segment_settled"].tap()
        XCTAssertTrue(app.buttons["splitFilter_segment_settled"].isSelected)

        app.buttons["tab_home"].tap()
        XCTAssertTrue(badge.waitForExistence(timeout: 5))
        badge.tap()
        XCTAssertTrue(openSegment.waitForExistence(timeout: 5))
        XCTAssertTrue(openSegment.isSelected, "Il secondo tocco sul badge deve riportare su Aperti")
    }

    func testHeroCreditsBadgeVisibleWithForecastOffWhileExpectedAndAccountsExcludeCredits() {
        let appOn = launchApp(includeInForecast: true)
        let expectedOnEl = appOn.descendants(matching: .any)["home_expectedBalance"].firstMatch
        XCTAssertTrue(expectedOnEl.waitForExistence(timeout: 12))
        let expectedOnLabel = expectedOnEl.label
        appOn.terminate()

        let appOff = launchApp(includeInForecast: false)
        let badgeOff = appOff.buttons["home_openCredits"]
        XCTAssertTrue(badgeOff.waitForExistence(timeout: 12), "Badge Da recuperare deve restare visibile con previsione OFF")
        XCTAssertTrue(badgeOff.label.contains("Da recuperare"))
        XCTAssertTrue(badgeOff.label.contains("26,66"))

        let expectedOffEl = appOff.descendants(matching: .any)["home_expectedBalance"].firstMatch
        if expectedOffEl.exists {
            XCTAssertNotEqual(expectedOffEl.label, expectedOnLabel, "Con previsione OFF il saldo atteso deve escludere i crediti")
        }

        // In Conti «A conti fatti» deve escludere i crediti (nessun sottotitolo «di cui … da recuperare»).
        appOff.buttons["tab_conti"].tap()
        XCTAssertTrue(appOff.descendants(matching: .any)["accounts_expectedTotal"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(appOff.descendants(matching: .any)["accounts_openCredits"].firstMatch.exists)

        // Torna in Home e verifica che il tocco sul badge con previsione OFF apra Movimenti → Da rimborsare → Aperti.
        appOff.buttons["tab_home"].tap()
        XCTAssertTrue(badgeOff.waitForExistence(timeout: 5))
        badgeOff.tap()
        XCTAssertTrue(appOff.buttons["txFilterBlock_Da rimborsare"].waitForExistence(timeout: 5))
        XCTAssertTrue(appOff.buttons["txFilterBlock_Da rimborsare"].isSelected)
        XCTAssertTrue(appOff.buttons["splitFilter_segment_open"].isSelected)
    }

    func testHeroCreditsBadgeWithHiddenBalanceAndAccessibilityXL() {
        let app = launchApp(
            includeInForecast: false,
            hideBalance: true,
            contentSize: "UICTContentSizeCategoryAccessibilityXL"
        )
        let badge = app.buttons["home_openCredits"]
        XCTAssertTrue(badge.waitForExistence(timeout: 12), "Badge non visibile con saldi nascosti e AX-XL")
        XCTAssertTrue(badge.label.contains("Da recuperare"))
        XCTAssertFalse(badge.label.contains("26,66"), "Importo reale esposto con saldi nascosti: \(badge.label)")
        XCTAssertTrue(badge.label.contains("••••"), "Atteso segnaposto oscurato nel badge: \(badge.label)")

        badge.tap()
        XCTAssertTrue(app.buttons["txFilterBlock_Da rimborsare"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["txFilterBlock_Da rimborsare"].isSelected)
        XCTAssertTrue(app.buttons["splitFilter_segment_open"].isSelected)
    }
}
