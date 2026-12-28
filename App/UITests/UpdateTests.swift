import Network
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
                               "-speechState", "ready"] + (more.contains("-backendURL") ? [] : ["-backendURL", "http://127.0.0.1:9"]) + more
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

    /// Very large text: the big button stays free, the banner comes below it.
    func testLargeTextKeepsTheButtonFree() {
        continueAfterFailure = false
        for size in ["AccessibilityM", "AccessibilityXXXL"] {
            let app = launch(["-showUpdate", "banner", "-showState", "finished", "-updateBannerClosed", "0",
                              "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"])
            let button = app.buttons["Übersetzen"], words = app.staticTexts["Neue Version verfügbar"]
            XCTAssertTrue(button.waitForExistence(timeout: 30))
            XCTAssertTrue(words.waitForExistence(timeout: 10))
            XCTAssertLessThanOrEqual(button.frame.maxY, words.frame.minY, "\(size): the banner lies on the big button")
            XCTAssertLessThan(button.frame.maxY, app.tabBars.firstMatch.frame.minY, "\(size): the big button is not on the screen")
            picture("update-banner-\(size)-top")
            for _ in 1...4 where !app.buttons["Aktualisieren"].isHittable { app.swipeUp() }
            XCTAssertTrue(app.buttons["Aktualisieren"].isHittable, "\(size): the banner cannot be reached")
            sleep(1)
            picture("update-banner-\(size)-end")
        }
    }

    /// The app asks a server, understands the answer, and the button leads out to Apple.
    func testAnswerFromAServerAndTheButton() throws {
        continueAfterFailure = false
        let server = try NWListener(using: .tcp, on: .any), ready = expectation(description: "server")
        let asked = expectation(description: "the app asks with its version")
        asked.assertForOverFulfill = false
        server.stateUpdateHandler = { if case .ready = $0 { ready.fulfill() } }
        server.newConnectionHandler = { c in
            c.start(queue: .global())
            c.receive(minimumIncompleteLength: 1, maximumLength: 8192) { data, _, _, _ in
                let hit = String(decoding: data ?? Data(), as: UTF8.self).hasPrefix("GET /v1/app?build=38 ")
                if hit { asked.fulfill() }
                let body = hit ? #"{"hint":"must","build":40,"url":"https://testflight.apple.com/join/Dankpd1S"}"# : "{}"
                let head = "HTTP/1.1 \(hit ? "200 OK" : "404 Not Found")\r\nContent-Type: application/json\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n"
                c.send(content: Data((head + body).utf8), completion: .contentProcessed { _ in c.cancel() })
            }
        }
        server.start(queue: .global())
        defer { server.cancel() }
        wait(for: [ready], timeout: 10)
        let app = launch(["-asBuild", "38", "-showState", "finished", "-backendURL", "http://127.0.0.1:\(server.port!.rawValue)"])
        wait(for: [asked], timeout: 30)
        // On a real Friday the same answer is only a banner.
        let friday = Calendar(identifier: .gregorian).component(.weekday, from: Date()) == 6
        XCTAssertTrue(app.staticTexts[friday ? "Neue Version verfügbar" : "Zeit für ein Update"].waitForExistence(timeout: 15))
        app.buttons["Aktualisieren"].tap()
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 15) || app.state != .runningForeground, "the button leads nowhere")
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
