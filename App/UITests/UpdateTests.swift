import XCTest

/// The banner for a new version and the screen that has to be followed.
final class UpdateTests: XCTestCase {
    private func picture(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func launch(_ more: [String], language: String = "de") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-skipOnboarding", "-statsAsked", "YES",
                               "-speechState", "ready", "-backendURL", "http://127.0.0.1:9"] + more
        app.launch()
        return app
    }

    func testBannerCanBeTappedAway() {
        continueAfterFailure = false
        let app = launch(["-showUpdate", "banner", "-showState", "finished", "-updateBannerClosed", "0"])
        let words = app.staticTexts["Neue Version verfügbar"]
        XCTAssertTrue(words.waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["Aktualisieren"].isHittable)
        XCTAssertTrue(app.buttons["Übersetzen"].isHittable, "the banner lies on the big button")
        XCTAssertFalse(app.staticTexts["Zeit für ein Update"].exists)
        picture("update-banner")
        app.buttons["Schließen"].firstMatch.tap()
        XCTAssertTrue(words.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Übersetzen"].isHittable)
    }

    func testMustLocksTheApp() {
        continueAfterFailure = false
        let app = launch(["-showUpdate", "must", "-showState", "finished"])
        XCTAssertTrue(app.staticTexts["Zeit für ein Update"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["Aktualisieren"].isHittable)
        sleep(1)
        picture("update-must")
        for name in ["Übersetzen", "Archiv", "Einstellungen"] {
            XCTAssertFalse(app.buttons[name].exists && app.buttons[name].isHittable, "\(name) can still be reached")
        }
    }

    /// A running khutbah, one that can be taken up again, a Friday, no answer from the server.
    func testNeverLocksWhenItMatters() {
        for state in ["reading", "running", "interrupted"] {
            let app = launch(["-showUpdate", "must", "-showState", state])
            sleep(5)
            XCTAssertFalse(app.staticTexts["Zeit für ein Update"].exists, "locked while \(state)")
            picture("update-not-\(state)")
        }
        var app = launch(["-showUpdate", "must", "-showFriday", "YES", "-showState", "finished"])
        XCTAssertTrue(app.staticTexts["Neue Version verfügbar"].waitForExistence(timeout: 30), "no banner on Friday")
        XCTAssertFalse(app.staticTexts["Zeit für ein Update"].exists, "locked on a Friday")
        app = launch(["-asBuild", "1", "-showState", "finished"])   // nobody answers there
        sleep(5)
        XCTAssertTrue(app.buttons["Übersetzen"].isHittable)
        XCTAssertFalse(app.staticTexts["Neue Version verfügbar"].exists)
    }

    func testLanguagesAndLargeText() {
        for language in ["en", "tr", "pl", "ar"] {
            for hint in ["banner", "must"] {
                _ = launch(["-showUpdate", hint, "-showState", "finished", "-updateBannerClosed", "0"], language: language)
                sleep(4)
                picture("update-\(hint)-\(language)")
            }
        }
        for hint in ["banner", "must"] {
            _ = launch(["-showUpdate", hint, "-showState", "finished", "-updateBannerClosed", "0",
                        "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
            sleep(4)
            picture("update-\(hint)-largest")
        }
    }
}
