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
        sleep(4)
        return app
    }

    /// The page with the notifications, which shows the card like the lock screen does.
    private func pullDown() {
        XCUIDevice.shared.press(.home)
        sleep(3)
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
        XCUIDevice.shared.press(.home)
        sleep(3)
        picture("lock-island")
        pullDown()
        allowIfAsked()
        picture("lock-running")
        let running = card("Übersetzung läuft")
        XCTAssertTrue(running.waitForExistence(timeout: 10), "no card")
        running.tap()
        let end = app.buttons["Khutba beenden"].firstMatch
        XCTAssertTrue(end.waitForExistence(timeout: 15), "the card does not lead to the khutbah")

        // Another start of the app: the old card goes, the new one says what is wrong.
        _ = launch("call")
        pullDown()
        picture("lock-stopped")
        XCTAssertTrue(card("Deine Übersetzung steht").waitForExistence(timeout: 10))
        XCTAssertFalse(card("Übersetzung läuft").exists, "the old card is still there")

        _ = launch("finished")
        pullDown()
        XCTAssertFalse(card("Übersetzung steht").exists, "a card without a translation")
    }

    func testArabicCard() {
        _ = launch("reading", "ar")
        pullDown()
        allowIfAsked()
        picture("lock-running-ar")
        XCTAssertTrue(card("الترجمة جارية").waitForExistence(timeout: 10))
    }

    /// iOS may ask below the first card whether the app may show more of them.
    private func allowIfAsked() {
        let yes = springboard.buttons.matching(NSPredicate(format: "label IN {'Allow', 'Always Allow', 'Erlauben'}")).firstMatch
        if yes.waitForExistence(timeout: 2) { yes.tap(); sleep(1) }
    }
}
