import XCTest

/// From the running khutbah to the saved one and into the archive.
final class EndTests: XCTestCase {
    private func picture(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func press(_ e: XCUIElement) { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }

    func testSavedKhutbahLeadsToArchive() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-skipOnboarding",
                               "-backendURL", "http://127.0.0.1:9", "-showState", "saved"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Gespeichert"].waitForExistence(timeout: 15))
        sleep(1)
        picture("1-saved")
        app.swipeUp()
        sleep(1)
        picture("2-saved-below")
        press(app.buttons["Fertig"].firstMatch)
        // The statistics question waits until the khutbah is put away.
        let no = app.alerts.buttons["Nein"]
        XCTAssertTrue(no.waitForExistence(timeout: 5), "the statistics question did not come")
        XCTAssertFalse(app.staticTexts["Gespeichert"].exists)
        picture("3-question")
        no.tap()

        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["Gespeichert"].waitForExistence(timeout: 15))
        app.swipeUp()
        press(app.buttons["Ganzer Text"].firstMatch)
        XCTAssertTrue(app.navigationBars["Khutba"].waitForExistence(timeout: 10), "the full text did not open")
        sleep(1)
        picture("4-full-text")
    }

    /// Scrolled back in the live text: a button leads to its end again.
    func testBackToTheLiveText() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-screenshotDemo", "-textScale", "2.4"]
        app.launch()
        XCTAssertTrue(app.buttons["Khutba beenden"].waitForExistence(timeout: 15))
        sleep(2)
        let back = app.buttons["Zum Live-Text"]
        XCTAssertFalse(back.exists, "at the end there is nothing to go back to")
        app.swipeDown(); app.swipeDown()
        XCTAssertTrue(back.waitForExistence(timeout: 5), "no way back to the live text")
        picture("5-scrolled-back")
        press(back)
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: back)
        wait(for: [gone], timeout: 5)
        sleep(1)
        picture("6-at-the-end")
        // The last words of the demo, the end of the verse 16:90.
        let last = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH '(90)'")).firstMatch
        XCTAssertTrue(last.exists, "the last verse is missing")
        XCTAssertLessThanOrEqual(last.frame.maxY, app.buttons["Khutba beenden"].frame.maxY, "the end of the text is not on the screen")
    }
}
