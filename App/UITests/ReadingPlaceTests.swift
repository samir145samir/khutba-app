import XCTest

/// While new sentences come every two seconds: the text stays where somebody
/// reads and follows only the reader who is at its end.
class ReadingPlaceTests: XCTestCase {
    private var app: XCUIApplication!
    private var list: XCUIElement { app.collectionViews.firstMatch }
    private var back: XCUIElement { app.buttons["Zum Live-Text"] }

    override func setUp() { continueAfterFailure = false }

    private func launch(_ size: String = "UICTContentSizeCategoryL") {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-skipOnboarding",
                               "-backendURL", "http://127.0.0.1:9", "-showState", "stream",
                               "-UIPreferredContentSizeCategoryName", size] + extra
        app.launch()
        XCTAssertTrue(list.waitForExistence(timeout: 15))
        sleep(6)
    }

    /// Another screen with the same text can run the same tests.
    var extra: [String] { [] }

    private func picture(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    /// The sentences on the screen: number and place.
    private func seen() -> [Int: CGFloat] {
        guard let all = try? app.snapshot() else { return [:] }
        let screen = list.frame
        var out: [Int: CGFloat] = [:]
        func look(_ e: XCUIElementSnapshot) {
            if let r = e.label.range(of: #"Satz \d+:"#, options: .regularExpression), e.elementType == .staticText,
               e.frame.maxY > screen.minY + 1, e.frame.minY < screen.maxY,   // largest letters: one sentence is taller than the list
               let n = Int(e.label[r].dropFirst(5).dropLast()) { out[n] = e.frame.minY }
            e.children.forEach(look)
        }
        look(all)
        return out
    }

    private func drag(_ points: CGFloat, hold: TimeInterval = 0.3) {
        let from = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: points)),
                   withVelocity: .slow, thenHoldForDuration: hold)
        sleep(1)
    }

    /// Nothing that was on the screen may move while new sentences come.
    private func staysPut(_ name: String, seconds: UInt32 = 9, line: UInt = #line) {
        let before = seen()
        XCTAssertFalse(before.isEmpty, "no sentence on the screen", line: line)
        sleep(seconds)
        let after = seen()
        picture(name)
        for (n, y) in before.sorted(by: { $0.key < $1.key }).prefix(2) {
            XCTAssertEqual(after[n] ?? -999, y, accuracy: 3, "\(name): sentence \(n) moved; before \(before), after \(after)", line: line)
        }
    }

    private func follows(_ name: String, line: UInt = #line) {
        let before = seen().keys.max() ?? 0
        sleep(7)
        let after = seen().keys.max() ?? 0
        picture(name)
        XCTAssertGreaterThan(after, before + 1, "\(name): the text does not follow", line: line)
        XCTAssertFalse(back.exists, "\(name): the button is there although the text follows", line: line)
    }

    func testFollowsUntouched() { launch(); follows("follows") }

    func testALittleBackStays() { launch(); drag(90); staysPut("a-little-back"); XCTAssertTrue(back.exists) }

    func testFarBackStays() {
        launch()
        list.swipeDown(); sleep(2)
        staysPut("far-back")
        XCTAssertTrue(back.exists)
        // The button leads to the end, and the text follows again.
        back.tap(); sleep(1)
        follows("button")
    }

    /// Every tap has to count, also while new text comes.
    func testButtonAnswersEveryTime() {
        launch()
        for round in 1...6 {
            list.swipeDown()
            XCTAssertTrue(back.waitForExistence(timeout: 4), "round \(round): no way back is offered")
            back.tap()
            let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: back)
            XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 4), .completed, "round \(round): the button did not answer")
        }
        sleep(1)
        follows("button-six-times")
    }

    func testHeldTextStays() {
        launch()
        let top = seen().keys.min() ?? 0
        drag(260, hold: 7)   // two sentences: one may come before the finger is down
        XCTAssertLessThanOrEqual(seen().keys.min() ?? 999, top, "the text went on under the finger")
        staysPut("held")
    }

    /// Back by hand, without the button.
    func testEndByHandFollows() {
        launch()
        drag(150)
        for _ in 0..<3 { list.swipeUp(velocity: .fast) }
        sleep(2)
        follows("by-hand")
    }

    func testLargestLetters() {
        launch("UICTContentSizeCategoryAccessibilityXXXL")
        for _ in 0..<4 { list.swipeDown() }
        sleep(2)
        staysPut("largest")
        back.tap(); sleep(1)
        follows("largest-button")
    }
}

/// The same for the khutbah that is translated on the iPhone.
final class LocalReadingPlaceTests: ReadingPlaceTests {
    override var extra: [String] { ["-localMode", "on", "-localStream", "YES", "-localPlain", "NO"] }
}
