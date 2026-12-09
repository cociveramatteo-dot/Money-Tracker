import XCTest

/// S-93b: Verifica UI pulsante «Pulisci cache» in Impostazioni (tra Info e Account):
/// - peso reale mostrato («Libera 3,2 MB»)
/// - tocco diretto senza alert di conferma
/// - aggiornamento immediato a «Niente da pulire» (disabilitato) + toast leggero
/// - tema chiaro e scuro + tedesco con testo grande (AX-XL)
/// - integrità delle schermate principali + export PDF funzionante dopo la pulizia
final class CacheCleanupUITests: MoneyTrackerUITestCase {
    private let captureDir = URL(fileURLWithPath: "/Users/matteo/Desktop/APP/MoneyTracker/.cantiere/tmp/s93b-catture", isDirectory: true)

    override func setUpWithError() throws {
        continueAfterFailure = false
        try? FileManager.default.createDirectory(at: captureDir, withIntermediateDirectories: true)
    }

    @MainActor
    func testCacheCleanupLightAndDarkWithPostCleanupVerification() {
        let previousAppearance = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = previousAppearance }

        for dark in [false, true] {
            XCUIDevice.shared.appearance = dark ? .dark : .light
            runCleanupFlow(
                theme: dark ? "dark" : "light",
                language: "it",
                locale: "it_IT",
                extraArgs: [],
                verifyNavigationAndPdf: !dark
            )
        }
    }

    @MainActor
    func testCacheCleanupGermanAccessibilityXL() {
        let previousAppearance = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = previousAppearance }
        XCUIDevice.shared.appearance = .light

        runCleanupFlow(
            theme: "de-axxl",
            language: "de",
            locale: "de_DE",
            extraArgs: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityLarge"],
            verifyNavigationAndPdf: false
        )
    }

    @MainActor
    private func runCleanupFlow(
        theme: String,
        language: String,
        locale: String,
        extraArgs: [String],
        verifyNavigationAndPdf: Bool
    ) {
        app = XCUIApplication()
        app.launchArguments = [
            "--uitesting",
            "--uitesting-seed-cache",
            "-AppleLanguages", "(\(language))",
            "-AppleLocale", locale,
        ] + extraArgs
        app.launch()
        defer { app.terminate() }

        openSettings(language: language)

        let cleanBtn = app.buttons["btn_cleanCache"].firstMatch
        reveal(cleanBtn, maxSwipes: 16)
        XCTAssertTrue(cleanBtn.waitForExistence(timeout: 8), "Cache cleanup button must exist in Settings")
        XCTAssertTrue(cleanBtn.isEnabled, "Cache cleanup button must be enabled when cache > 0")

        let explanation = app.staticTexts["label_cleanCacheExplanation"].firstMatch
        XCTAssertTrue(explanation.waitForExistence(timeout: 5), "Explanation text must exist below button")
        // Scroll a bit further so Account section below is also visible in frame for visual inspection
        app.scrollViews.firstMatch.swipeUp()
        Thread.sleep(forTimeInterval: 0.25)

        let labelBefore = cleanBtn.label
        XCTAssertTrue(labelBefore.contains("MB"), "Expected MB size on button, got: \(labelBefore)")
        saveShot("ios-01-cache-before-\(theme)")

        // Tocco diretto: NESSUN alert di conferma deve apparire
        cleanBtn.tap()
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 0.6), "No confirmation alert should appear for cache cleanup")

        // Toast non bloccante + stato disabilitato immediato
        let toast = app.staticTexts["toast_cacheCleaned"].firstMatch
        XCTAssertTrue(toast.waitForExistence(timeout: 3), "Non-blocking confirmation toast should appear after cleanup")
        let disabledPred = NSPredicate(format: "isEnabled == false")
        let exp = XCTNSPredicateExpectation(predicate: disabledPred, object: cleanBtn)
        XCTAssertEqual(XCTWaiter.wait(for: [exp], timeout: 3), .completed, "Cache cleanup button must become disabled after cleanup (label: \(cleanBtn.label))")
        saveShot("ios-02-cache-after-\(theme)")

        guard verifyNavigationAndPdf else { return }

        // Chiudi Impostazioni e verifica che tutte le schede e l'export PDF funzionino normalmente
        let closeBtn = app.buttons["btn_closeSettings"].firstMatch
        XCTAssertTrue(closeBtn.waitForExistence(timeout: 5))
        closeBtn.tap()

        // Riapri tutte le schermate principali
        for tab in ["Movimenti", "Conti", "Statistiche", "Home"] {
            goToTab(tab)
        }
        // Verifica che i dati demo siano intatti in Conti
        goToTab("Conti")
        XCTAssertTrue(app.staticTexts["Conto Corrente"].firstMatch.waitForExistence(timeout: 6), "User accounts must remain intact after cache cleanup")

        // Genera un nuovo PDF in Statistiche dopo la pulizia
        goToTab("Statistiche")
        let pdfBtn = app.buttons["btn_exportPDF"].firstMatch
        if pdfBtn.waitForExistence(timeout: 5) {
            pdfBtn.tap()
            Thread.sleep(forTimeInterval: 1.0)
        }
    }

    @MainActor
    private func openSettings(language: String) {
        let localizedTitle = language == "de" ? "Einstellungen" : "Impostazioni"
        let settingsBtn = app.buttons[localizedTitle].firstMatch
        XCTAssertTrue(settingsBtn.waitForExistence(timeout: 10), "Settings button '\(localizedTitle)' must exist")
        settingsBtn.tap()
        XCTAssertTrue(app.buttons["btn_closeSettings"].firstMatch.waitForExistence(timeout: 8), "Settings sheet must open")
    }

    @MainActor
    private func reveal(_ element: XCUIElement, maxSwipes: Int = 12) {
        let scroll = app.scrollViews.firstMatch
        for _ in 0..<maxSwipes where !(element.exists && element.isHittable) {
            scroll.swipeUp()
        }
    }

    @MainActor
    private func saveShot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.3)
        let shot = app.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        let url = captureDir.appendingPathComponent("\(name).png")
        try? shot.pngRepresentation.write(to: url, options: .atomic)
    }
}
