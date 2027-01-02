import XCTest

/// Both notifications as they appear on the phone, and their switches.
/// Debug build: the notification comes a few seconds after the app is left.
final class NoticeTests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    private func picture(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func press(_ e: XCUIElement) { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }

    private func launch(_ more: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-skipOnboarding",
                               "-backendURL", "http://127.0.0.1:9"] + more
        app.launch()
        return app
    }

    func testNotificationsComeAndCanBeSwitchedOff() {
        continueAfterFailure = false
        // Allowed already when the simulator was used before.
        var app = launch(["-askNotices", "YES"])
        let next = app.buttons["Weiter"].firstMatch
        if app.staticTexts["Wir melden uns nur, wenn es wichtig ist"].waitForExistence(timeout: 8) {
            press(next)
            let question = springboard.alerts.firstMatch
            XCTAssertTrue(question.waitForExistence(timeout: 10), "Apple's question did not come")
            question.buttons.element(boundBy: 1).tap()
        }
        for (kind, title) in [("stopped", "Deine Übersetzung steht"), ("friday", "Jumu'a mubarak")] {
            app = launch(["-showNotice", kind])
            XCTAssertTrue(app.buttons["Übersetzen"].waitForExistence(timeout: 30), "the start screen did not come")
            // A slow simulator loses the first press while the app still opens.
            for _ in 1...5 where app.state == .runningForeground {
                XCUIDevice.shared.press(.home)
                // Background or already suspended; the notification does not wait for long.
                for _ in 1...50 where app.state == .runningForeground { usleep(100_000) }
            }
            XCTAssertNotEqual(app.state, .runningForeground, "the app did not go away")
            // The banner is one element whose label holds title and text.
            let banner = springboard.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
            XCTAssertTrue(banner.waitForExistence(timeout: 20), "\(kind): no notification")
            sleep(2)   // it slides in
            picture("notice-\(kind)")
            sleep(6)
        }
        app = launch(["-showSettings", "YES", "-showNoticeSettings", "YES"])
        let stopped = app.switches["Wenn die Übersetzung stehen bleibt"].firstMatch
        XCTAssertTrue(stopped.waitForExistence(timeout: 10))
        sleep(2)
        XCTAssertEqual(stopped.value as? String, "1", "not on by itself")
        let friday = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Freitags um'")).firstMatch
        XCTAssertEqual(friday.value as? String, "1", "not on by itself")
        picture("settings-on")
        // The page scrolls to the switches first: a tap while it moves hits something else.
        var place = friday.frame, still = 0
        for _ in 1...40 where still < 4 {
            usleep(250_000)
            still = friday.frame == place ? still + 1 : 0
            place = friday.frame
        }
        friday.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        func goesOff(_ seconds: TimeInterval) -> XCTWaiter.Result {
            let off = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '0'"), object: friday)
            return XCTWaiter().wait(for: [off], timeout: seconds)
        }
        var result = goesOff(4)
        if result != .completed {
            // The simulator sometimes loses a tap (by hand 8 of 8 worked). One more, no third,
            // and the picture and the log show that it was needed.
            picture("settings-first-tap-lost")
            print("NoticeTests: the first tap on the switch was lost, tapping once more")
            friday.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            result = goesOff(8)
        }
        picture("settings-friday-off")
        XCTAssertEqual(result, .completed, "the switch for Fridays did not go off")
        XCTAssertEqual(stopped.value as? String, "1", "one switch must not move the other")
        friday.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()

        // "Important updates" come from the server: nobody gets them without a yes.
        app = launch(["-askUpdates", "YES", "-pushAsked", "NO", "-pushWanted", "NO"])
        let yes = app.buttons["Ja, schreibt mir"].firstMatch
        XCTAssertTrue(app.staticTexts["Auch bei wichtigen Updates?"].waitForExistence(timeout: 20), "the question did not come")
        XCTAssertTrue(app.buttons["Nein danke"].exists)
        sleep(1)
        picture("ask-updates")
        press(yes)
        XCTAssertTrue(app.buttons["Übersetzen"].waitForExistence(timeout: 10))
        sleep(2)
        app = launch(["-showSettings", "YES", "-showNoticeSettings", "YES"])
        let updates = app.switches["Wichtige Updates"].firstMatch
        XCTAssertTrue(updates.waitForExistence(timeout: 10))
        sleep(2)
        XCTAssertEqual(updates.value as? String, "1", "the yes was lost")
        picture("settings-updates-on")
    }
}
