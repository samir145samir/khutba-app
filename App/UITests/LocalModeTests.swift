import XCTest

/// The switch for the translation on the iPhone, and a known hadith in its box.
/// Needs no model: what is shown here is only drawn.
final class LocalModeTests: XCTestCase {
    private func launch(_ more: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-skipOnboarding", "-statsAsked", "YES", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"] + more
        app.launch()
        return app
    }

    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testSwitchIsOnlyThereForOurPhones() {
        var app = launch(["-showSettings", "YES", "-localMode", "off", "-speechState", "ready", "-speechStateTr", "ready"])
        let toggle = app.switches["localMode"]
        for _ in 0..<4 where !toggle.exists || !toggle.isHittable { app.swipeUp() }
        XCTAssertTrue(toggle.exists)
        XCTAssertFalse(toggle.isEnabled, "without the model there is nothing to switch to")
        picture("local-switch")
        app.terminate()
        app = launch(["-showSettings", "YES"])
        XCTAssertTrue(app.staticTexts["Einstellungen"].waitForExistence(timeout: 20))
        for _ in 0..<2 { app.swipeUp() }
        XCTAssertFalse(app.switches["localMode"].exists)
    }

    /// Switching leaves the person where they are, and no page of the menu goes away.
    func testSwitchStaysInSettings() {
        let app = launch(["-showSettings", "YES", "-localMode", "on", "-speechState", "ready", "-speechStateTr", "ready"])
        let toggle = app.switches["localMode"]
        for _ in 0..<4 where !toggle.exists || !toggle.isHittable { app.swipeUp() }
        XCTAssertEqual(toggle.value as? String, "1")
        for page in ["Live", "Archiv", "Einstellungen"] { XCTAssertTrue(app.buttons[page].exists, page) }
        XCTAssertTrue(app.buttons["Einstellungen"].isSelected, "the menu marks another page")
        picture("local-on")
        toggle.tap()
        sleep(1)
        XCTAssertEqual(toggle.value as? String, "0")
        XCTAssertTrue(toggle.isHittable, "the app left the settings")
        for page in ["Live", "Archiv", "Einstellungen"] { XCTAssertTrue(app.buttons[page].exists, page) }
        XCTAssertTrue(app.buttons["Einstellungen"].isSelected, "the menu marks another page")
        picture("local-off")
        app.buttons["Live"].tap()
        XCTAssertFalse(app.buttons["Textgröße und Ansicht"].waitForExistence(timeout: 2), "still the page of the phone")
    }

    func testHadithBoxAndWayBack() {
        let app = launch(["-localMode", "on"])
        let archive = app.buttons["Archiv"]
        XCTAssertTrue(archive.waitForExistence(timeout: 20))
        archive.tap()
        let row = app.cells.firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        XCTAssertTrue(app.staticTexts["Das wurde in deiner Khutba gesagt"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Sahih Muslim 2699"].exists)
        picture("local-hadith")
        XCTAssertFalse(app.buttons["Live"].exists, "the menu lies on the open khutbah")
        app.buttons["Zurück"].tap()
        let live = app.buttons["Live"]
        XCTAssertTrue(live.waitForExistence(timeout: 10))
        live.tap()
        app.buttons["Textgröße und Ansicht"].tap()
        let back = app.buttons["localModeOff"]
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        picture("local-menu")
        back.tap()
        XCTAssertTrue(back.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Einstellungen"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Textgröße und Ansicht"].waitForNonExistence(timeout: 10), "still the page of the phone")
    }
}
