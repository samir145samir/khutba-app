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
        let no = app.buttons["Nein"]
        XCTAssertTrue(no.waitForExistence(timeout: 5), "the statistics question did not come")
        XCTAssertFalse(app.staticTexts["Gespeichert"].exists)
        sleep(1)
        XCTAssertTrue(app.buttons["Ja, mitzählen"].isHittable, "only one answer")
        picture("3-question")
        no.tap()
        XCTAssertTrue(no.waitForNonExistence(timeout: 5), "the question stays")

        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["Gespeichert"].waitForExistence(timeout: 15))
        app.swipeUp()
        press(app.buttons["Ganzer Text"].firstMatch)
        XCTAssertTrue(app.buttons["Teilen"].waitForExistence(timeout: 10) && app.buttons["Zurück"].exists, "the full text did not open")
        XCTAssertFalse(app.buttons["Archiv"].exists, "the menu lies on the full text")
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
                                   "-backendURL", "http://127.0.0.1:9", "-showState", "reading", "-pairedTV", "NO",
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
            for _ in 0..<3 where !tv.isHittable { app.swipeUp() }
            press(tv)
            XCTAssertTrue(app.staticTexts["Öffne diese Adresse am Fernseher"].waitForExistence(timeout: 5), "\(name): the address did not open")
            sleep(1)
            picture("8-\(name)-sheet")
            app.swipeDown(velocity: .fast)
            XCTAssertTrue(menu.waitForExistence(timeout: 5) && app.buttons["Khutba beenden"].exists, "\(name): the khutbah is gone")
            app.terminate()
        }
    }

    /// One step on each page: the address, the code, connected.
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
            for _ in 0..<3 where !tv.isHittable { app.swipeUp() }
            press(tv)
            let next = app.buttons["Code eingeben"], field = app.textFields["pair-code"], keys = app.keyboards.firstMatch
            XCTAssertTrue(next.waitForExistence(timeout: 5), "\(name): no first step")
            sleep(1)
            picture("9-\(name)-address")
            XCTAssertTrue(next.isHittable, "\(name): the button is not on the screen")
            let box = app.descendants(matching: .any)["tv-address"].firstMatch
            XCTAssertTrue(box.exists, "\(name): no address")
            XCTAssertLessThanOrEqual(box.frame.maxY, next.frame.minY, "\(name): the address lies behind the button")
            next.tap()
            // The keyboard comes by itself and covers nothing.
            XCTAssertTrue(field.waitForExistence(timeout: 5), "\(name): no field for the code")
            XCTAssertTrue(keys.waitForExistence(timeout: 8), "\(name): the keyboard stays closed")
            sleep(2)
            picture("10-\(name)-code")
            // A simulator that believes in a real keyboard keeps it below the screen.
            XCTAssertLessThan(keys.frame.minY, app.windows.firstMatch.frame.maxY - 100, "\(name): the keyboard is not on the screen")
            XCTAssertLessThanOrEqual(field.frame.maxY, keys.frame.minY + 1, "\(name): the keyboard covers the field")
            XCTAssertGreaterThan(field.frame.minY, 60, "\(name): the field is above the screen")
            field.typeText("48291")
            // A slow machine is still typing when typeText comes back.
            for _ in 0..<20 where field.value as? String != "48291" { usleep(500_000) }
            XCTAssertEqual(field.value as? String, "48291")
            // The sixth digit sends the code. There is no server here.
            sleep(1)
            XCTAssertTrue(keys.exists, "\(name): the keyboard closed while typing")
            field.typeText("5")
            let answer = app.staticTexts["Server nicht erreichbar. Prüfe deine Internetverbindung."].firstMatch
            XCTAssertTrue(answer.waitForExistence(timeout: 20), "\(name): no word about the failure")
            sleep(1)
            picture("11-\(name)-failed")
            app.buttons["Zurück"].firstMatch.tap()
            XCTAssertTrue(next.waitForExistence(timeout: 5), "\(name): no way back")
            app.terminate()

            // A phone that is connected says only that.
            app.launchArguments = app.launchArguments.map { $0 == "NO" ? "YES" : $0 } + ["-showTV", "YES"]
            app.launch()
            XCTAssertTrue(app.staticTexts["Dieses Handy ist verbunden"].waitForExistence(timeout: 15), "\(name): not connected")
            sleep(1)
            picture("12-\(name)-connected")
            let another = app.buttons["Anderen Fernseher verbinden"]
            XCTAssertTrue(another.isHittable, "\(name): the button is not on the screen")
            another.tap()
            XCTAssertTrue(next.waitForExistence(timeout: 5), "\(name): no other TV")
            app.terminate()
        }
    }
}
