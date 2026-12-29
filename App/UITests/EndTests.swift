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

    /// The address for the TV can be shared while the khutbah runs.
    func testTVAddressDuringTheKhutbah() {
        continueAfterFailure = false
        for (name, size) in [("tv", "UICTContentSizeCategoryL"), ("tv-large", "UICTContentSizeCategoryAccessibilityXXXL")] {
            let app = XCUIApplication()
            app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-skipOnboarding",
                                   "-backendURL", "http://127.0.0.1:9", "-showState", "reading",
                                   "-UIPreferredContentSizeCategoryName", size]
            app.launch()
            let menu = app.buttons["Schriftgröße und Sprache"]
            XCTAssertTrue(menu.waitForExistence(timeout: 15))
            sleep(1)
            press(menu)
            let tv = app.buttons["Fernseher in der Moschee"]
            XCTAssertTrue(tv.waitForExistence(timeout: 5), "\(name): no TV in the menu")
            sleep(1)
            picture("7-\(name)-menu")
            for _ in 0..<3 where !tv.isHittable { app.sliders.firstMatch.swipeUp() }
            press(tv)
            XCTAssertTrue(app.staticTexts["Fernseher in der Moschee"].waitForExistence(timeout: 5), "\(name): the address did not open")
            sleep(1)
            picture("8-\(name)-sheet")
            app.swipeDown(velocity: .fast)
            XCTAssertTrue(menu.waitForExistence(timeout: 5) && app.buttons["Khutba beenden"].exists, "\(name): the khutbah is gone")
            app.terminate()
        }
    }

    /// The code from the TV is typed in below its address.
    func testPairingWithTheTV() {
        continueAfterFailure = false
        for (name, size) in [("pair", "UICTContentSizeCategoryL"), ("pair-large", "UICTContentSizeCategoryAccessibilityXXXL")] {
            let app = XCUIApplication()
            app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-skipOnboarding",
                                   "-backendURL", "http://127.0.0.1:9", "-showState", "reading", "-pairedTV", "NO",
                                   "-UIPreferredContentSizeCategoryName", size]
            app.launch()
            let menu = app.buttons["Schriftgröße und Sprache"]
            XCTAssertTrue(menu.waitForExistence(timeout: 15))
            sleep(1)
            press(menu)
            let tv = app.buttons["Fernseher in der Moschee"]
            XCTAssertTrue(tv.waitForExistence(timeout: 5), "\(name): no TV in the menu")
            for _ in 0..<3 where !tv.isHittable { app.sliders.firstMatch.swipeUp() }
            press(tv)
            let field = app.textFields["pair-code"], pair = app.buttons["Koppeln"]
            XCTAssertTrue(field.waitForExistence(timeout: 5), "\(name): no field for the code")
            for _ in 0..<8 where !field.isHittable { app.swipeUp() }
            sleep(1)
            picture("9-\(name)-empty")
            XCTAssertFalse(pair.isEnabled, "\(name): can be sent without a code")
            field.tap()
            let keys = app.keyboards.firstMatch
            _ = keys.waitForExistence(timeout: 5)
            sleep(2)
            if keys.exists { XCTAssertLessThanOrEqual(pair.frame.maxY, keys.frame.minY + 1, "\(name): the keyboard covers the button") }
            picture("9-\(name)-keyboard")
            field.typeText("482915")
            XCTAssertEqual(field.value as? String, "482915")
            sleep(1)
            XCTAssertFalse(keys.exists, "\(name): the keyboard stays open")
            picture("10-\(name)-code")
            XCTAssertTrue(pair.isEnabled, "\(name): the code cannot be sent")
            for _ in 0..<4 where !pair.isHittable { app.swipeUp() }
            press(pair)
            let answer = app.staticTexts["Server nicht erreichbar. Prüfe deine Internetverbindung."].firstMatch
            XCTAssertTrue(answer.waitForExistence(timeout: 20), "\(name): no word about the failure")
            app.terminate()
        }
    }
}
