import XCTest

/// Both notifications as they appear on the phone, and their switches.
/// Debug build: the notification comes after a few seconds.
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
            sleep(4)
            XCUIDevice.shared.press(.home)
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
        friday.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        sleep(1)
        XCTAssertEqual(friday.value as? String, "0")
        XCTAssertEqual(stopped.value as? String, "1", "one switch must not move the other")
        friday.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    }
}
