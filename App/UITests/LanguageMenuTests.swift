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

    /// Scrolls to the last language, stays there for a while and chooses it.
    private func chooseLast(_ app: XCUIApplication, _ name: String) {
        let first = app.buttons["English"].firstMatch, last = app.buttons["中文"].firstMatch
        let open = first.waitForExistence(timeout: 5)
        picture("\(name)-1-open")
        XCTAssertTrue(open, "\(name): the menu did not open")
        for _ in 0..<6 where !(last.exists && last.isHittable) {
            let from = app.buttons["Bosanski"].firstMatch.exists ? app.buttons["Bosanski"].firstMatch : app.buttons["Italiano"].firstMatch
            guard from.exists else { break }
            let start = from.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.02, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -260)))
        }
        XCTAssertTrue(last.exists && last.isHittable, "\(name): the last language cannot be reached")
        let before = last.frame
        sleep(5)   // the download goes on; the menu must stay where it is
        picture("\(name)-2-scrolled")
        XCTAssertTrue(last.exists && last.isHittable, "\(name): the menu jumped back")
        XCTAssertEqual(last.frame.midY, before.midY, accuracy: 2, "\(name): the menu moved")
        last.tap()
        sleep(1)
        picture("\(name)-3-chosen")
        XCTAssertFalse(first.exists, "\(name): the menu is still open")
        XCTAssertTrue(app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS '中文' OR value CONTAINS '中文'")).firstMatch.exists,
                      "\(name): the choice is not shown")
    }

    func testSettingsDuringDownload() {
        continueAfterFailure = false
        let app = launch(["-showSettings", "YES"])
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Übersetzen in'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "no row for the language")
        sleep(1)
        picture("settings-0-closed")
        print("TREE", row.debugDescription)
        row.tap()
        chooseLast(app, "settings")
    }

    func testReadingScreenDuringDownload() {
        continueAfterFailure = false
        let app = launch(["-showState", "reading", "-showTextSize", "YES"])
        let menu = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sprache'")).firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10), "no menu for the language")
        sleep(1)
        menu.tap()
        chooseLast(app, "reading")
    }
}
