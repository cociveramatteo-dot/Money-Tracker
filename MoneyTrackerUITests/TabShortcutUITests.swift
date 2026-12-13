import XCTest

/// Barra a sole icone, pressione lunga, pannelli scorciatoie e calendario delle aperture.
@MainActor
final class TabShortcutUITests: MoneyTrackerUITestCase {

    nonisolated private static let outputDir = "/Users/matteo/Desktop/APP/MoneyTracker/.cantiere/tmp/barra"

    override func setUpWithError() throws {
        continueAfterFailure = false
        try? FileManager.default.createDirectory(atPath: Self.outputDir, withIntermediateDirectories: true)
    }

    private func launch(_ extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"] + extra
        app.launch()
        XCTAssertTrue(app.buttons["tab_home"].waitForExistence(timeout: 8))
    }

    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.7)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(Self.outputDir)/\(name).png"))
    }

    private func hold(_ tab: String) {
        app.buttons[tab].press(forDuration: 1.4)
        XCTAssertTrue(app.buttons["shortcutPanel_close"].waitForExistence(timeout: 4), tab)
    }

    private func close() {
        app.buttons["shortcutPanel_close"].tap()
        XCTAssertFalse(app.buttons["shortcutPanel_close"].waitForExistence(timeout: 1))
    }

    func testPanelsAndShortcuts() throws {
        launch()
        shot("01-home")
        hold("tab_home")
        shot("02-pannello-home")
        app.buttons["shortcut_fixedExpenses"].tap()
        XCTAssertTrue(app.buttons["chip_fixedDirection"].waitForExistence(timeout: 4))
        shot("03-spese-fisse")
        hold("tab_movimenti")
        shot("04-pannello-movimenti")
        close()
        // Dal pannello di un'altra scheda: la scheda non cambia finché non si sceglie.
        hold("tab_statistiche")
        XCTAssertTrue(app.buttons["calendar_counter"].exists)
        shot("05-calendario")
        app.buttons["calendar_counter"].tap()
        shot("06-calendario-percentuale")
        app.buttons["calendar_previous"].tap()
        shot("07-calendario-mese-prima")
        close()
        hold("tab_pianifica")
        shot("08-pannello-pianifica")
        app.buttons["shortcut_budgetHistory"].tap()
        shot("09-storico")
        app.terminate()
        launch()
        hold("tab_conti")
        shot("10-pannello-conti")
        app.buttons["shortcut_newAccount"].tap()
        shot("11-nuovo-conto")
        app.terminate()
        launch()
        hold("tab_home")
        app.buttons["shortcut_whatIf"].tap()
        shot("12-e-se")
    }

    /// Capitolo del giro sui pannelli: li apre uno per uno.
    func testShortcutsChapter() throws {
        launch(["-S91StartTour", "shortcuts"])
        for n in 1...6 {
            XCTAssertTrue(app.descendants(matching: .any)["guide_tour_bubble_6.\(n)"].firstMatch.waitForExistence(timeout: 8), "6.\(n)")
            shot("tour-6-\(n)")
            app.buttons[n == 6 ? "guide_tour_finish" : "guide_tour_next"].tap()
        }
        XCTAssertTrue(app.descendants(matching: .any)["guide_chapter_done_shortcuts"].firstMatch.waitForExistence(timeout: 8))
    }

    /// «E se?» si prova tenendo premuta la Home.
    func testWhatIfStepThroughPanel() throws {
        launch(["-S91StartTour", "planning"])
        XCTAssertTrue(app.descendants(matching: .any)["guide_tour_bubble_2.1"].firstMatch.waitForExistence(timeout: 8))
        shot("tour-2-1")
        app.buttons["shortcut_whatIf"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["guide_tour_bubble_2.2"].firstMatch.waitForExistence(timeout: 8))
    }

    /// Il «?» lavora sulla schermata vera: pallini numerati senza salti.
    func testHelpMapsSkipMissingElements() throws {
        launch()
        app.buttons["btn_homeMapHelp"].tap()
        XCTAssertTrue(app.buttons["guide_map_pin_1"].waitForExistence(timeout: 6))
        shot("aiuto-home")
        app.buttons["tab_pianifica"].tap()
        app.buttons["btn_planningMapHelp"].tap()
        XCTAssertTrue(app.buttons["guide_map_pin_1"].waitForExistence(timeout: 6))
        shot("aiuto-pianifica")
        app.buttons["tab_statistiche"].tap()
        app.buttons["btn_statisticsMapHelp"].tap()
        XCTAssertTrue(app.buttons["guide_map_pin_1"].waitForExistence(timeout: 6))
        shot("aiuto-statistiche")
    }
}
