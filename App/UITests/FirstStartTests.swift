import XCTest

/// The app as somebody gets it from the App Store: freshly installed, nothing
/// allowed yet. Runs on the Release build, without any launch argument that
/// changes what the app does.
final class FirstStartTests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    private func picture(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    /// Our own screen first. Apple's question only after the button.
    func testExplainsLocationBeforeAppleAsks() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .location)
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        picture("1-start")

        let next = app.buttons["Weiter"].firstMatch // the same screen also lies behind it
        XCTAssertTrue(next.waitForExistence(timeout: 10), "our own location screen is missing")
        // Nobody taps for ten seconds: Apple must not ask by itself.
        for second in 1...10 {
            XCTAssertFalse(springboard.alerts.firstMatch.exists, "Apple asked after \(second) s without a tap")
            if second == 2 { picture("2-our-screen") }
            sleep(1)
        }
        // The glass button reports itself as covered, so tap its place on the screen.
        next.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let question = springboard.alerts.firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10), "Apple's question did not come")
        picture("3-apple-asks")
        question.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.buttons["Übersetzen"].waitForExistence(timeout: 10), "the start screen did not come")
        picture("4-ready")
    }
}
