import XCTest

/// The prayer begins: a countdown, "No, go on", and the end by itself.
final class PrayerEndTests: XCTestCase {
    private func picture(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func launch(_ size: String = "UICTContentSizeCategoryL") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-skipOnboarding", "-statsAsked", "YES",
                               "-backendURL", "http://127.0.0.1:9", "-showState", "ending", "-UIPreferredContentSizeCategoryName", size]
        app.launch()
        return app
    }

    func testNoGoesOn() {
        continueAfterFailure = false
        for (name, size) in [("normal", "UICTContentSizeCategoryL"), ("large", "UICTContentSizeCategoryAccessibilityXXXL")] {
            let app = launch(size)
            let no = app.buttons["Nein, weiter"]
            XCTAssertTrue(no.waitForExistence(timeout: 15), "\(name): no countdown")
            sleep(2)   // it still moves
            picture("56-prayer-\(name)")
            XCTAssertTrue(app.buttons["Jetzt beenden"].exists)
            if !no.isHittable { app.swipeUp() }
            no.tap()
            let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: no)
            wait(for: [gone], timeout: 5)
            sleep(22)   // longer than the countdown
            XCTAssertTrue(app.buttons["Khutba beenden"].exists, "\(name): it ended although the person said no")
            app.terminate()
        }
    }

    func testEndsByItself() {
        let app = launch()
        XCTAssertTrue(app.buttons["Nein, weiter"].waitForExistence(timeout: 15), "no countdown")
        // Without a saved khutbah the same line goes on after this sentence.
        let why = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Das Gebet hat begonnen, deshalb hört dein Handy nicht mehr zu.'")).firstMatch
        XCTAssertTrue(why.waitForExistence(timeout: 30), "it did not end, or does not say why")
        XCTAssertFalse(app.buttons["Khutba beenden"].exists)
        picture("57-prayer-ended")
    }
}
