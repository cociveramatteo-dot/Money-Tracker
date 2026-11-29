import XCTest

/// S-71d · §11.2: import del backup demo in app vuota, Aggiungi con doppioni, Sostituisci con
/// doppia conferma, Annulla dal banner, file non valido, AX-XL tedesco, chiaro/scuro.
/// Usa `-ImportUITestHarness` (solo DEBUG): archivio in memoria separato e file scelti da un menu.
final class ImportFlowUITests: MoneyTrackerUITestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    private func launch(language: String = "it", size: String = "UICTContentSizeCategoryL") {
        app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-ImportUITestHarness",
                               "-AppleLanguages", "(\(language))", "-AppleLocale", language,
                               "-UIPreferredContentSizeCategoryName", size]
        app.launch()
    }

    @MainActor
    private func openImportSection(settingsLabel: String = "Impostazioni") {
        let gear = app.buttons[settingsLabel]
        XCTAssertTrue(gear.waitForExistence(timeout: 10), "Pulsante Impostazioni non trovato")
        gear.tap()
        let importButton = app.buttons["settings_importData"]
        XCTAssertTrue(importButton.waitForExistence(timeout: 5))
        for _ in 0..<10 where !importButton.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(importButton.isHittable, "Riga «Importa dati…» non raggiungibile")
    }

    @MainActor
    private func choose(_ harnessFile: String) {
        app.buttons["settings_importData"].tap()
        let option = app.buttons[harnessFile]
        XCTAssertTrue(option.waitForExistence(timeout: 5), "Voce \(harnessFile) non trovata")
        option.tap()
    }

    @MainActor
    @discardableResult
    private func waitForPreview() -> XCUIElement {
        let apply = app.buttons["import_apply"]
        XCTAssertTrue(apply.waitForExistence(timeout: 15), "Anteprima non apparsa")
        return apply
    }

    @MainActor
    private func waitForBanner() {
        XCTAssertTrue(app.staticTexts["import_bannerText"].waitForExistence(timeout: 15), "Banner di esito non apparso")
    }

    @MainActor
    private func importFullDemo() {
        choose("Backup demo")
        let apply = waitForPreview()
        XCTAssertTrue(apply.isEnabled)
        apply.tap()
        waitForBanner()
    }

    @MainActor
    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: - Test

    @MainActor
    func testDemoBackupIntoEmptyAppAndUndoFromBanner() {
        launch()
        openImportSection()
        choose("Backup demo")
        let apply = waitForPreview()
        XCTAssertFalse(app.buttons["import_mode_add"].exists, "In app vuota non si chiede Aggiungi/Sostituisci")
        XCTAssertTrue(apply.isEnabled)
        XCTAssertTrue(apply.label.contains("Importa"), "Il pulsante deve dire cosa importa: \(apply.label)")
        shot("s71-anteprima-vuota-light")
        apply.tap()

        waitForBanner()
        shot("s71-banner-light")
        let undo = app.buttons["import_bannerUndo"]
        XCTAssertTrue(undo.exists)
        undo.tap()

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "Conferma di Annulla non apparsa")
        XCTAssertTrue(alert.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "senza conto")).firstMatch.exists,
                      "Manca l'avviso sui movimenti che restano senza conto")
        shot("s71-conferma-annulla-aggiungi-light")
        alert.buttons["Annulla importazione"].tap()

        XCTAssertTrue(app.staticTexts["import_sectionMessage"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["settings_undoImport"].exists)
    }

    @MainActor
    func testAddWithDuplicatesThenReplaceWithDoubleConfirmation() {
        launch()
        openImportSection()
        importFullDemo()

        choose("Backup demo ridotto")
        let apply = waitForPreview()
        XCTAssertTrue(app.buttons["import_mode_add"].exists, "Con dati presenti si chiede Aggiungi/Sostituisci")
        XCTAssertTrue(app.descendants(matching: .any)["import_alreadyPresent"].exists, "Mancano i già presenti")
        XCTAssertFalse(apply.isEnabled, "Niente di nuovo in Aggiungi: pulsante spento")
        shot("s71-aggiungi-doppioni-light")

        app.buttons["import_mode_replace"].tap()
        let deletions = app.descendants(matching: .any)["import_deletions"]
        XCTAssertTrue(deletions.waitForExistence(timeout: 10), "Elenco di ciò che verrà eliminato non apparso")
        XCTAssertTrue(apply.isEnabled)
        shot("s71-sostituisci-light")
        apply.tap()

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "Seconda conferma di Sostituisci non apparsa")
        XCTAssertTrue(alert.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "copia di sicurezza")).firstMatch.exists)
        shot("s71-conferma-sostituisci-light")
        alert.buttons["Sostituisci tutto"].tap()
        waitForBanner()

        app.buttons["import_bannerUndo"].tap()
        let undoAlert = app.alerts.firstMatch
        XCTAssertTrue(undoAlert.waitForExistence(timeout: 5))
        XCTAssertTrue(undoAlert.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "andrà perso")).firstMatch.exists,
                      "Manca l'avviso su ciò che si perde annullando un Sostituisci")
        shot("s71-conferma-annulla-sostituisci-light")
        undoAlert.buttons["Indietro"].tap()
    }

    @MainActor
    func testInvalidFileShowsHumanError() {
        launch()
        openImportSection()
        choose("File non valido")
        let message = app.staticTexts["import_failureMessage"]
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        XCTAssertTrue(message.label.contains("File non leggibile"))
        shot("s71-errore-light")
        app.buttons["import_failureClose"].tap()
        XCTAssertTrue(app.buttons["settings_importData"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["import_failureMessage"].exists)
    }

    @MainActor
    func testGermanAXXL() {
        launch(language: "de", size: "UICTContentSizeCategoryAccessibilityXL")
        openImportSection(settingsLabel: "Einstellungen")
        choose("Backup demo")
        let apply = waitForPreview()
        XCTAssertTrue(apply.isHittable, "Pulsante Importa non raggiungibile in AX-XL")
        XCTAssertTrue(apply.label.contains("importieren"), apply.label)
        shot("s71-anteprima-de-axxl")
        app.swipeUp()
        shot("s71-anteprima-de-axxl-sotto")
        apply.tap()
        waitForBanner()
        shot("s71-banner-de-axxl")
    }

    @MainActor
    /// Da lanciare con il simulatore già in scuro (`xcrun simctl ui <id> appearance dark`):
    /// qui `XCUIDevice.appearance` non cambia l'aspetto dell'app (come in SentieroStatisticsUITests).
    func testDarkAppearance() {
        launch()
        openImportSection()
        importFullDemo()
        shot("s71-banner-dark")
        choose("Backup demo ridotto")
        waitForPreview()
        app.buttons["import_mode_replace"].tap()
        shot("s71-sostituisci-dark")
        app.buttons["import_cancel"].tap()
        choose("File non valido")
        XCTAssertTrue(app.staticTexts["import_failureMessage"].waitForExistence(timeout: 10))
        shot("s71-errore-dark")
    }
}
