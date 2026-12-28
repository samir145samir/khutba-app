import XCTest

/// The languages can be scrolled while the screen behind them changes: a
/// running download draws it anew with every megabyte. Debug build.
final class LanguageMenuTests: XCTestCase {
    private func picture(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func launch(_ more: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-skipOnboarding",
                               "-backendURL", "http://127.0.0.1:9", "-speechState", "counting"] + more
        app.launch()
        return app
    }

    /// Opens the menu, scrolls to its other end, stays there for a while and
    /// chooses the language there. A test before may have left the last one.
    private func chooseOtherEnd(_ app: XCUIApplication, _ row: XCUIElement, _ name: String) {
        picture("\(name)-0-closed")
        let atEnd = "\(row.label) \(row.value ?? "")".contains("中文")
        let goal = atEnd ? "English" : "中文"
        // At the very edge: all of the row opens the menu.
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5)).tap()
        let chosen = app.buttons[atEnd ? "中文" : "Deutsch"].firstMatch, there = app.buttons[goal].firstMatch
        let open = chosen.waitForExistence(timeout: 5) || there.exists
        picture("\(name)-1-open")
        XCTAssertTrue(open, "\(name): the menu did not open")
        // Always inside the menu: a drag that begins beside it would close it.
        let x = chosen.frame.midX, height = app.frame.height
        let low = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: height * 0.6))
        let high = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: height * 0.3))
        for _ in 0..<4 where !(there.exists && there.isHittable) {
            if atEnd { high.press(forDuration: 0.02, thenDragTo: low) } else { low.press(forDuration: 0.02, thenDragTo: high) }
        }
        picture("\(name)-2-scrolled")
        XCTAssertTrue(there.exists && there.isHittable, "\(name): the other end cannot be reached")
        let before = there.frame
        sleep(5)   // the download goes on; the menu must stay where it is
        picture("\(name)-3-later")
        XCTAssertTrue(there.exists && there.isHittable, "\(name): the menu jumped back")
        XCTAssertEqual(there.frame.midY, before.midY, accuracy: 2, "\(name): the menu moved")
        there.tap()
        sleep(1)
        picture("\(name)-4-chosen")
        XCTAssertFalse(app.buttons["Bosanski"].exists || app.buttons["Hausa"].exists, "\(name): the menu is still open")
        XCTAssertTrue("\(row.label) \(row.value ?? "")".contains(goal), "\(name): the choice is not shown")
    }

    func testSettingsDuringDownload() {
        continueAfterFailure = false
        let app = launch(["-showSettings", "YES"])
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Übersetzen in'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "no row for the language")
        sleep(1)
        chooseOtherEnd(app, row, "settings")
    }

    func testReadingScreenDuringDownload() {
        continueAfterFailure = false
        let app = launch(["-showState", "reading", "-showTextSize", "YES"])
        let menu = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sprache'")).firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10), "no menu for the language")
        sleep(1)
        chooseOtherEnd(app, menu, "reading")
    }
}
