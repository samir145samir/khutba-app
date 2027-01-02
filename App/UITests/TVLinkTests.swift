import XCTest

/// The app and the page on the TV, connected for real: a local server and a
/// browser on the Mac, both run by backend/e2e/tv-test.mjs, which also starts
/// this test. Without them it does nothing.
final class TVLinkTests: XCTestCase {
    private var control: String { ProcessInfo.processInfo.environment["TV_CONTROL"] ?? "" }

    private func picture(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    /// Asks the person in front of the TV. The answer comes when the TV shows it.
    private func tv(_ what: String, _ query: [URLQueryItem] = [], file: StaticString = #filePath, line: UInt = #line) throws -> String {
        var c = try XCTUnwrap(URLComponents(string: "\(control)/\(what)"))
        c.queryItems = query.isEmpty ? nil : query
        var request = URLRequest(url: try XCTUnwrap(c.url))
        request.timeoutInterval = 150
        let done = expectation(description: what)
        var text = "", status = 0
        URLSession.shared.dataTask(with: request) { data, response, error in
            text = data.map { String(decoding: $0, as: UTF8.self) } ?? "\(String(describing: error))"
            status = (response as? HTTPURLResponse)?.statusCode ?? 0
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 160)
        XCTAssertEqual(status, 200, "TV, \(what): \(text)", file: file, line: line)
        return text
    }

    func testConnectAndRead() throws {
        try XCTSkipIf(control.isEmpty, "only with backend/e2e/tv-test.mjs")
        continueAfterFailure = false
        let sound = try XCTUnwrap(ProcessInfo.processInfo.environment["TV_SOUND"])
        let server = try XCTUnwrap(ProcessInfo.processInfo.environment["TV_SERVER"])
        let base = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-skipOnboarding", "-backendURL", server]
        let app = XCUIApplication()

        // As the person does it: settings, the address, the code.
        app.launchArguments = base + ["-showSettings", "YES"]
        app.launch()
        let row = app.buttons["Fernseher in der Moschee"].firstMatch
        XCTAssertTrue(app.navigationBars["Einstellungen"].waitForExistence(timeout: 20), "no settings")
        sleep(1)
        // The list only knows the rows that are on the screen.
        for _ in 0..<5 where !(row.exists && row.isHittable) { app.swipeUp(velocity: .slow); sleep(1) }
        XCTAssertTrue(row.exists, "no TV in the settings")
        row.tap()
        let address = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '/tv/'")).firstMatch
        XCTAssertTrue(address.waitForExistence(timeout: 40), "no address")
        picture("1-address")
        let code = try tv("open", [URLQueryItem(name: "address", value: address.label)])
        XCTAssertEqual(code.count, 6, "the TV shows no code: \(code)")

        app.buttons["Code eingeben"].tap()
        let field = app.textFields["pair-code"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the keyboard stays closed")
        field.typeText(code)
        XCTAssertTrue(app.staticTexts["Mit dem Fernseher verbunden"].waitForExistence(timeout: 20), "the app does not say that it is connected")
        sleep(1)
        picture("2-connected")
        XCTAssertEqual(try tv("joined"), "Handy verbunden")

        // How the TV looks: a second language from here, the size from there.
        // The settings below have a button with the same word.
        let ready = app.buttons.matching(identifier: "Fertig").allElementsBoundByIndex.first { $0.isHittable }
        try XCTUnwrap(ready, "no button to close the page").tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let second = app.buttons["Zweite Sprache"]
        XCTAssertTrue(second.waitForExistence(timeout: 20), "no settings for the TV")
        sleep(1)
        picture("2b-look-one")
        second.tap()
        let english = app.buttons["English"].firstMatch
        XCTAssertTrue(english.waitForExistence(timeout: 5), "no list of languages")
        english.tap()
        XCTAssertEqual(try tv("two"), "de+en")
        sleep(1)
        picture("2c-look-two")
        app.sliders["tv-size"].adjust(toNormalizedSliderPosition: 1)
        sleep(1)
        picture("2d-look-large")
        // The finger of the test does not always get to the very end: what counts
        // is that the TV has the size that the slider shows, one step smaller.
        let steps = ["2.8", "3.3", "3.8", "4.5", "5.2", "6", "7", "8"]
        let step = Int((app.sliders["tv-size"].normalizedSliderPosition * 7).rounded())
        XCTAssertGreaterThan(step, 4, "the slider did not move")
        XCTAssertEqual(try tv("smaller"), steps[max(step - 1, 0)], "the TV did not take the size from the app")
        app.terminate()

        // The khutbah, from a file instead of the microphone.
        app.launchArguments = base + ["-testAudio", sound, "-testSpeed", "1", "-testSound", "YES"]
        app.launch()
        let text = try tv("text")
        XCTAssertFalse(text.isEmpty)
        picture("3-khutbah")
        XCTAssertEqual(try tv("stays"), "75 s", "the connection does not last")
        picture("4-after-a-minute")
        app.terminate()
    }
}
