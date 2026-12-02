import XCTest

final class AuthWelcomeUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testWelcomeButtonsBadgeAndEmailNavigation() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-UITestAuthWelcome", "-UITestLastLoginMethod", "google"]
        app.launch()

        let appleBtn = app.buttons["btn_authApple"]
        let googleBtn = app.buttons["btn_authGoogle"]
        let emailBtn = app.buttons["btn_authEmail"]

        XCTAssertTrue(appleBtn.waitForExistence(timeout: 5), "Apple button should be visible")
        XCTAssertTrue(googleBtn.exists, "Google button should be visible")
        XCTAssertTrue(emailBtn.exists, "Email button should be visible")
        XCTAssertTrue(app.buttons["link_privacy"].exists, "Privacy link should be visible")
        XCTAssertTrue(app.buttons["link_terms"].exists, "Terms link should be visible")

        // Accessibility label of Google button includes the "Ultimo usato" / "Last used" badge
        XCTAssertTrue(
            googleBtn.label.contains(","),
            "Last used button accessibility label should include last-used indicator: \(googleBtn.label)"
        )

        // Tapping unconfigured Google shows clear message, never crashes
        googleBtn.tap()
        let errorLabel = app.staticTexts["auth_welcome_error"]
        XCTAssertTrue(errorLabel.waitForExistence(timeout: 3), "Unconfigured Google should show clear error")

        // Tapping "Continua con email" opens existing LoginView
        emailBtn.tap()
        let passwordField = app.descendants(matching: .any)["field_loginPassword"]
        XCTAssertTrue(passwordField.waitForExistence(timeout: 5), "LoginView should open from Continua con email")
    }
}
