import XCTest

/// The app as somebody gets it from the App Store: freshly installed, nothing
/// allowed yet. Runs on the Release build, without any launch argument that
/// changes what the app does; only the language of the khutbah is set for the second half.
final class FirstStartTests: XCTestCase {
    private let noticesTitle = "Wir melden uns nur, wenn es wichtig ist"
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
        // No server behind it: a test must not start a khutbah on the real one.
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-backendURL", "http://127.0.0.1:9"]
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
        let translate = app.buttons["Übersetzen"]
        XCTAssertTrue(translate.waitForExistence(timeout: 10), "the start screen did not come")
        picture("4-ready")
        XCTAssertFalse(app.buttons["Nur mitlesen"].exists)

        // One question after the other: the language (and its download), then the notifications.
        let load = app.staticTexts["In welcher Sprache ist deine Khutba?"].firstMatch
        XCTAssertTrue(load.waitForExistence(timeout: 10), "the question about the language did not come first")
        XCTAssertFalse(app.staticTexts[noticesTitle].exists, "two questions at once")
        sleep(1)
        picture("4a-language")
        // Nothing is chosen for the person; the button names what it loads.
        XCTAssertFalse(app.buttons["Laden (506 MB)"].firstMatch.isEnabled, "something can be loaded before a language is chosen")
        press(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Türkisch'")).firstMatch)
        XCTAssertTrue(app.buttons["Laden (506 MB)"].firstMatch.isEnabled, "a language is chosen and nothing can be loaded")
        sleep(1)
        picture("4a-language-turkish")
        press(app.buttons["Nicht jetzt"].firstMatch)
        XCTAssertTrue(app.staticTexts[noticesTitle].waitForExistence(timeout: 10), "the card about notifications did not come")
        XCTAssertFalse(load.exists, "two questions at once")
        XCTAssertFalse(springboard.alerts.firstMatch.exists, "Apple asked before our card was read")
        sleep(1)
        picture("4b-notices")
        press(app.buttons["Weiter"].firstMatch)
        XCTAssertTrue(question.waitForExistence(timeout: 10), "Apple's question about notifications did not come")
        picture("4c-apple-asks-notices")
        question.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.staticTexts[noticesTitle].waitForNonExistence(timeout: 5))

        // The first khutbah: consent, Apple's question, Do Not Disturb.
        press(translate)
        // Arabic needs the speech recognition on the phone: without it the size comes first.
        XCTAssertTrue(app.staticTexts["Sprachmodelle einmal laden"].firstMatch.waitForExistence(timeout: 10), "the question about the download did not come")
        XCTAssertFalse(springboard.alerts.firstMatch.exists, "Apple asked for the microphone before anything was explained")
        sleep(1)
        picture("4d-download")
        press(app.buttons["Nicht jetzt"].firstMatch)

        // An Urdu khutbah needs no download (a test cannot load 473 MB), so the way goes on.
        app.terminate()
        app.launchArguments += ["-sourceLang", "ur"]
        app.launch()
        XCTAssertTrue(translate.waitForExistence(timeout: 10), "the start screen did not come back")
        // Notifications are allowed now: the one about the owner's own comes at the next start.
        let updates = app.staticTexts["Auch bei wichtigen Updates?"].firstMatch
        XCTAssertTrue(updates.waitForExistence(timeout: 20), "the question about important updates did not come")
        sleep(1)
        picture("4e-updates")
        press(app.buttons["Nein danke"].firstMatch)
        XCTAssertTrue(updates.waitForNonExistence(timeout: 5), "the question about important updates stays")
        sleep(1)
        press(translate)
        let agree = app.buttons["Zustimmen und übersetzen"].firstMatch
        XCTAssertTrue(agree.waitForExistence(timeout: 10), "the consent did not come")
        XCTAssertFalse(springboard.alerts.firstMatch.exists, "Apple asked for the microphone before the consent")
        picture("5-consent")
        press(agree)
        // The app asks at once, but a slow simulator needed 17 s to show it (28 Dec 2026).
        XCTAssertTrue(question.waitForExistence(timeout: 45), "Apple's question for the microphone did not come")
        picture("6-apple-asks-microphone")
        question.buttons.element(boundBy: 1).tap()
        let go = app.buttons["Weiter zur Khutba"].firstMatch
        XCTAssertTrue(go.waitForExistence(timeout: 15), "Do Not Disturb did not come up")
        sleep(3)
        picture("7-do-not-disturb")
        press(go)
        XCTAssertTrue(go.waitForNonExistence(timeout: 5), "Do Not Disturb cannot be tapped away")
        picture("8-listening")
        XCTAssertFalse(app.tabBars.firstMatch.isHittable, "the tab bar is in the way while reading")

        // Leaving asks first, and tapping twice by mistake ends nothing.
        let end = app.buttons["Khutba beenden"].firstMatch
        XCTAssertTrue(end.waitForExistence(timeout: 5))
        let place = end.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        place.tap()
        let yes = app.buttons["Ja, beenden"].firstMatch
        XCTAssertTrue(yes.waitForExistence(timeout: 5), "ending did not ask")
        sleep(1)
        picture("9-end")
        place.tap()
        XCTAssertTrue(yes.waitForNonExistence(timeout: 5))
        XCTAssertTrue(end.exists, "a second tap ended the khutbah")
        press(end)
        XCTAssertTrue(yes.waitForExistence(timeout: 5))
        sleep(1)
        press(yes)
        XCTAssertTrue(translate.waitForExistence(timeout: 10), "the way back to the start screen is missing")
        picture("10-back")
    }

    /// Glass buttons report themselves as covered, so tap their place.
    private func press(_ e: XCUIElement) { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
}
