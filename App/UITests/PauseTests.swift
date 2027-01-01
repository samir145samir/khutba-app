import XCTest

/// Pause and "Go on" during the khutbah.
final class PauseTests: XCTestCase {
    private func picture(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func testPauseAndGoOn() {
        continueAfterFailure = false
        for (name, size, look) in [("dark", "UICTContentSizeCategoryL", "Dark"), ("light", "UICTContentSizeCategoryL", "Light"),
                                   ("large", "UICTContentSizeCategoryAccessibilityXXXL", "Dark")] {
            XCUIDevice.shared.appearance = look == "Dark" ? .dark : .light
            let app = XCUIApplication()
            app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-skipOnboarding", "-statsAsked", "YES",
                                   "-backendURL", "http://127.0.0.1:9", "-showState", "reading",
                                   "-UIPreferredContentSizeCategoryName", size]
            app.launch()
            let pause = app.buttons["Pause"], on = app.buttons["Weiter"], end = app.buttons["Khutba beenden"]
            XCTAssertTrue(pause.waitForExistence(timeout: 20), "\(name): no Pause button")
            sleep(1)
            picture("55-pause-\(name)-1-running")
            let width = app.windows.firstMatch.frame.width
            XCTAssertTrue(pause.frame.minX >= 0 && end.frame.maxX <= width && pause.frame.maxX <= end.frame.minX, "\(name): the buttons do not fit")
            pause.tap()
            XCTAssertTrue(on.waitForExistence(timeout: 5), "\(name): not paused")
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Gerade wird nichts übersetzt'")).firstMatch.waitForExistence(timeout: 5)
                          || app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Gerade wird nichts übersetzt'")).firstMatch.exists,
                          "\(name): nothing says that it is paused")
            XCTAssertFalse(pause.exists)
            sleep(1)
            picture("55-pause-\(name)-2-paused")
            on.tap()
            XCTAssertTrue(pause.waitForExistence(timeout: 5), "\(name): it did not go on")
            // Ending is possible from the pause too, and asks first.
            pause.tap()
            XCTAssertTrue(on.waitForExistence(timeout: 5))
            end.tap()
            XCTAssertTrue(app.buttons["Ja, beenden"].waitForExistence(timeout: 5), "\(name): no question before the end")
            app.terminate()
        }
    }
}
