import XCTest

/// The card on the lock screen and at the camera while this phone translates.
/// Only a real phone shows whether iOS takes changes while it is locked.
final class LockCardTests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    private func picture(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func launch(_ state: String, _ language: String = "de") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-skipOnboarding", "-statsAsked", "YES",
                               "-backendURL", "http://127.0.0.1:9", "-showState", state, "-lockCard", "YES"]
        app.launch()
        // Only the open app may bring the card up, and a slow simulator takes long to open it.
        let page = ["de": state == "finished" ? "Übersetzen" : "Khutba beenden", "ar": "إنهاء الخطبة"][language]!
        XCTAssertTrue(app.buttons[page].firstMatch.waitForExistence(timeout: 40), "\(state) did not come")
        sleep(3)
        return app
    }

    /// A slow simulator loses the first press while the app still opens.
    private func leave(_ app: XCUIApplication) {
        for _ in 1...5 where app.state == .runningForeground {
            XCUIDevice.shared.press(.home)
            for _ in 1...50 where app.state == .runningForeground { usleep(100_000) }
        }
        XCTAssertNotEqual(app.state, .runningForeground, "the app did not go away")
        sleep(3)
    }

    /// The page with the notifications, which shows the card like the lock screen does.
    private func pullDown(from app: XCUIApplication) {
        leave(app)
        let top = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.005))
        top.press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.9)))
        sleep(3)
    }

    private func card(_ text: String) -> XCUIElement {
        springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    func testCardShowsTheTranslationAndLeadsToIt() {
        continueAfterFailure = false
        let app = launch("reading")
        leave(app)
        picture("lock-island")
        pullDown(from: app)
        allowIfAsked()
        picture("lock-running")
        let running = card("Übersetzung läuft")
        XCTAssertTrue(running.waitForExistence(timeout: 10), "no card")
        running.tap()
        let end = app.buttons["Khutba beenden"].firstMatch
        XCTAssertTrue(end.waitForExistence(timeout: 15), "the card does not lead to the khutbah")

        // Another start of the app: the old card goes, the new one says what is wrong.
        pullDown(from: launch("call"))
        picture("lock-stopped")
        XCTAssertTrue(card("Deine Übersetzung steht").waitForExistence(timeout: 10))
        XCTAssertFalse(card("Übersetzung läuft").exists, "the old card is still there")

        pullDown(from: launch("finished"))
        XCTAssertFalse(card("Übersetzung steht").exists, "a card without a translation")
    }

    /// Pause, go on and end from the card, without the app on the screen.
    func testButtonsOnTheCard() {
        continueAfterFailure = false
        pullDown(from: launch("reading"))
        allowIfAsked()
        func press(_ name: String) {
            let b = springboard.buttons[name].firstMatch
            XCTAssertTrue(b.waitForExistence(timeout: 10), "no button \(name)")
            b.tap()
        }
        picture("lock-buttons-1-running")
        press("Pause")
        XCTAssertTrue(card("Pausiert").waitForExistence(timeout: 10), "not paused")
        sleep(2)   // it still moves
        picture("lock-buttons-2-paused")
        press("Weiter")
        XCTAssertTrue(card("Übersetzung läuft").waitForExistence(timeout: 10), "it did not go on")
        let end = springboard.buttons["Khutba beenden"].firstMatch.frame
        press("Khutba beenden")
        XCTAssertTrue(card("Khutba beenden?").waitForExistence(timeout: 10), "ended without a question")
        sleep(2)   // it still moves
        picture("lock-buttons-3-question")
        // A second tap on the same place ends nothing.
        let yes = springboard.buttons["Ja, beenden"].firstMatch, no = springboard.buttons["Nein, weiter"].firstMatch
        XCTAssertLessThan(yes.frame.maxX, no.frame.minX, "the answers stand the wrong way round")
        XCTAssertFalse(yes.frame.intersects(end), "a double tap would end the khutbah")
        XCTAssertTrue(no.frame.contains(CGPoint(x: end.midX, y: end.midY)), "\"No\" is not where the button was")
        press("Nein, weiter")
        XCTAssertTrue(card("Übersetzung läuft").waitForExistence(timeout: 10))
        press("Khutba beenden")
        press("Ja, beenden")
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: card("Khutba beenden?"))
        wait(for: [gone], timeout: 10)
        sleep(2)
        XCTAssertFalse(card("Übersetzung läuft").exists, "the card is still there")
    }

    /// The translation stands still: then "End khutbah" is the only button.
    func testDoubleTapEndsNothingWhenItStandsStill() {
        continueAfterFailure = false
        pullDown(from: launch("call"))
        allowIfAsked()
        XCTAssertTrue(card("Deine Übersetzung steht").waitForExistence(timeout: 10), "no card")
        let end = springboard.buttons["Khutba beenden"].firstMatch
        XCTAssertTrue(end.waitForExistence(timeout: 10))
        let place = end.frame
        end.tap()
        let yes = springboard.buttons["Ja, beenden"].firstMatch, no = springboard.buttons["Nein, weiter"].firstMatch
        XCTAssertTrue(yes.waitForExistence(timeout: 10), "ended without a question")
        sleep(2)   // it still moves
        picture("lock-stopped-question")
        XCTAssertFalse(yes.frame.intersects(place), "a double tap would end the khutbah")
        XCTAssertTrue(no.frame.contains(CGPoint(x: place.midX, y: place.midY)))
    }

    func testArabicCard() {
        pullDown(from: launch("reading", "ar"))
        picture("lock-running-ar")
        XCTAssertTrue(card("الترجمة جارية").waitForExistence(timeout: 10))
        allowIfAsked()
    }

    /// iOS may ask below the first card whether the app may show more of them.
    private func allowIfAsked() {
        let yes = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label IN {'Allow', 'Always Allow', 'Erlauben'}")).firstMatch
        if yes.waitForExistence(timeout: 5) { yes.tap(); sleep(2) }
    }
}
