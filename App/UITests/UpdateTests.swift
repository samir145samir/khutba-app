import CoreLocation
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
        // Wait until the app really shows that state, then a moment more.
        for (state, sign) in [("reading", "Khutba beenden"), ("running", "Die Khutba läuft gerade"),
                              ("interrupted", "Die App wurde geschlossen. Tippe, um weiterzumachen."), ("unsure", "Neue Version verfügbar")] {
            let app = launch(["-showUpdate", "must", "-showState", state])
            let there = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", sign)).firstMatch
            let end = Date().addingTimeInterval(40)
            while !there.exists && Date() < end {
                XCTAssertFalse(app.staticTexts["Zeit für ein Update"].exists, "locked before \(state)")
                usleep(200_000)
            }
            XCTAssertTrue(there.exists, "the state \(state) did not come")
            sleep(3)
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
            // The notice between the two comes only after the search for a khutbah, and moves the banner down.
            let notice = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Lange hat niemand gesprochen'")).firstMatch
            XCTAssertTrue(notice.waitForExistence(timeout: 30), "\(size): the notice did not come")
            XCTAssertLessThanOrEqual(notice.frame.maxY, words.frame.minY, "\(size): the banner lies on the notice")
            XCTAssertLessThanOrEqual(button.frame.maxY, words.frame.minY, "\(size): the banner lies on the big button")
            XCTAssertLessThan(button.frame.maxY, app.tabBars.firstMatch.frame.minY, "\(size): the big button is not on the screen")
            picture("update-banner-\(size)-top")
            for _ in 1...6 where !app.buttons["Aktualisieren"].isHittable { app.swipeUp() }
            XCTAssertTrue(app.buttons["Aktualisieren"].isHittable, "\(size): the banner cannot be reached")
            sleep(1)
            picture("update-banner-\(size)-end")
        }
    }

    /// Answers like our server: this version must go, and the khutbahs nearby after some seconds.
    private final class Server {
        let listener: NWListener
        private let lock = NSLock()
        private var seen: [String] = []
        var asked: [String] { lock.lock(); defer { lock.unlock() }; return seen }
        var address: String { "http://127.0.0.1:\(listener.port!.rawValue)" }

        init(near: String, after seconds: Double) throws {
            listener = try NWListener(using: .tcp, on: .any)
            let up = DispatchSemaphore(value: 0)
            listener.stateUpdateHandler = { if case .ready = $0 { up.signal() } }
            listener.newConnectionHandler = { [weak self] c in
                c.start(queue: .global())
                c.receive(minimumIncompleteLength: 1, maximumLength: 8192) { data, _, _, _ in
                    let path = String(decoding: data ?? Data(), as: UTF8.self).split(separator: " ").dropFirst().first.map(String.init) ?? ""
                    if let self { self.lock.lock(); self.seen.append(path); self.lock.unlock() }
                    var body = "", wait = 0.0
                    if path == "/v1/app?build=38" { body = #"{"hint":"must","build":40,"url":"https://testflight.apple.com/join/Dankpd1S"}"# }
                    if path == "/v1/locate" { body = #"{"near":[\#(near)],"open":true,"stopped":false}"#; wait = seconds }
                    let head = "HTTP/1.1 \(body.isEmpty ? "404 Not Found" : "200 OK")\r\nContent-Type: application/json\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n"
                    DispatchQueue.global().asyncAfter(deadline: .now() + wait) {
                        c.send(content: Data((head + body).utf8), completion: .contentProcessed { _ in c.cancel() })
                    }
                }
            }
            listener.start(queue: .global())
            _ = up.wait(timeout: .now() + 10)
        }
    }

    private func waitFor(_ seconds: Double, _ done: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end { if done() { return true }; usleep(200_000) }
        return done()
    }

    /// The real way, without pictures: the server says "must" long before the
    /// search for a khutbah has ended. The simulator must have the location allowed.
    private func open(_ server: Server) -> XCUIApplication {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(coordinate: .init(latitude: 52.5208, longitude: 13.4095),
            altitude: 30, horizontalAccuracy: 10, verticalAccuracy: 10, timestamp: Date()))
        let app = launch(["-asBuild", "38", "-backendURL", server.address])
        XCTAssertTrue(waitFor(30) { server.asked.contains("/v1/app?build=38") }, "the app does not ask with its version")
        XCTAssertTrue(waitFor(60) { server.asked.contains("/v1/locate") }, "no search: is the location allowed in the simulator?")
        return app
    }

    func testNotLockedBeforeAndAfterAKhutbahIsFound() throws {
        continueAfterFailure = false
        let server = try Server(near: #"{"session":"abcdef-123456","live":true,"lat":52.5208,"lon":13.4095}"#, after: 6)
        defer { server.listener.cancel() }
        let app = open(server)
        // Six seconds of search, then the khutbah: the app connects to it.
        let end = Date().addingTimeInterval(15)
        while Date() < end {
            XCTAssertFalse(app.staticTexts["Zeit für ein Update"].exists, "locked although a khutbah is here")
            usleep(200_000)
        }
        XCTAssertTrue(server.asked.contains { $0.hasPrefix("/v1/session/abcdef-123456/") }, "the khutbah was not found")
    }

    func testLockedOnceNoKhutbahIsFoundAndTheButton() throws {
        continueAfterFailure = false
        let server = try Server(near: "", after: 4)
        defer { server.listener.cancel() }
        let app = open(server)
        XCTAssertFalse(app.staticTexts["Zeit für ein Update"].exists, "locked before the search has ended")
        // On a real Friday the same answer is only a banner.
        let friday = Calendar(identifier: .gregorian).component(.weekday, from: Date()) == 6
        XCTAssertTrue(app.staticTexts[friday ? "Neue Version verfügbar" : "Zeit für ein Update"].waitForExistence(timeout: 20))
        app.buttons["Aktualisieren"].tap()
        // `wait` lets the test hear of the change; asking `state` in a sleeping loop does not.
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
