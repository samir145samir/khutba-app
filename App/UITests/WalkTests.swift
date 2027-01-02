import XCTest

/// Walks through the app as a curious person does: every switch, every button, in
/// any order. Nothing may throw the person onto another page, hide the menu for
/// good, lead to a page without a way out, or end the app.
final class WalkTests: XCTestCase {
    private let menu = ["Live", "Archiv", "Einstellungen"]
    private var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }

    private func launch(_ more: [String]) {
        app = XCUIApplication()
        app.launchArguments = ["-skipOnboarding", "-statsAsked", "YES", "-backendURL", "http://127.0.0.1:9",
                               "-speechState", "ready", "-speechStateTr", "ready",
                               "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"] + more
        app.launch()
        XCTAssertTrue(app.buttons["Live"].waitForExistence(timeout: 20))
        sleep(2)
    }

    private func picture(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    /// Each switch on and off again: the page stays, the menu stays.
    func testEverySwitchStaysOnItsPage() {
        launch(["-showSettings", "YES", "-localMode", "on"])
        var done: Set<String> = []
        for _ in 0..<9 {
            for toggle in app.switches.allElementsBoundByIndex where toggle.exists && toggle.isHittable && toggle.isEnabled && !done.contains(toggle.label) {
                let name = toggle.label, same = app.switches[name].firstMatch
                // Not below the menu.
                guard same.frame.maxY < app.buttons["Live"].frame.minY - 4 else { continue }
                done.insert(name)
                for turn in 1...2 {
                    // The way back to the local translation needs its model.
                    if name == "Auf dem iPhone übersetzen" && turn == 2 { break }
                    same.tap()
                    usleep(900_000)
                    let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
                    if alert.exists { alert.buttons.element(boundBy: alert.buttons.count - 1).tap(); sleep(1) }
                    XCTAssertTrue(same.exists && same.isHittable, "\(name), tap \(turn): the app left the page")
                    for page in menu { XCTAssertTrue(app.buttons[page].isHittable, "\(name), tap \(turn): \(page) is gone") }
                }
            }
            app.swipeUp(velocity: .slow)
        }
        picture("switches")
        print("WALK switches: \(done.sorted())")
        XCTAssertTrue(done.contains("Auf dem iPhone übersetzen"))
        XCTAssertGreaterThan(done.count, 5)
    }

    /// Live, Archive, Settings in a quick turn.
    func testMenuInAnyOrder() {
        launch(["-showState", "archive", "-archiveCount", "6"])
        for round in 0..<8 {
            for page in menu.shuffled() {
                app.buttons[page].tap()
                XCTAssertTrue(app.buttons[page].isSelected, "round \(round): \(page) was not opened")
                for other in menu { XCTAssertTrue(app.buttons[other].isHittable, "round \(round): \(other) is gone") }
            }
        }
    }

    /// The same way every time, so that a red run can be looked at again.
    private struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state ^ (state >> 29)
        }
    }

    func testAnyButtonFromTheStart() { walk([], seed: 7) }
    func testAnyButtonWithArchive() { walk(["-showState", "archive", "-archiveCount", "6"], seed: 11) }
    func testAnyButtonWhileReading() { walk(["-showSettings", "YES"], seed: 23, sample: true) }
    func testAnyButtonOnTheIPhone() { walk(["-localMode", "on"], seed: 42) }

    private func walk(_ args: [String], seed: UInt64, sample: Bool = false) {
        launch(args)
        if sample {
            let play = app.buttons["Beispiel-Khutba abspielen"].firstMatch
            for _ in 0..<8 where !play.exists || play.frame.maxY > app.buttons["Live"].frame.minY { app.swipeUp() }
            play.tap()
            XCTAssertTrue(app.buttons["Khutba beenden"].firstMatch.waitForExistence(timeout: 10), "the sample did not begin")
        }
        // These lead out of the app, or load hundreds of megabytes.
        let out = ["Datenschutzerklärung", "Fragen und Antworten", "Schreib uns", "Einstellungen öffnen", "Laden", "Aktualisieren",
                   "Teilen", "Als PDF teilen", "Als Text teilen", "Löschen", "Diktieren"]
        var dice = Dice(state: seed), way: [String] = [], seen: [String: Int] = [:]
        for step in 1...70 {
            XCTAssertEqual(app.state, .runningForeground, "ended after \(way.suffix(6))")
            var open: [XCUIElement] = []
            for look in 0..<4 {
                open = (app.buttons.allElementsBoundByIndex + app.switches.allElementsBoundByIndex).filter { b in
                    b.exists && b.isEnabled && !b.label.isEmpty && b.isHittable && !out.contains { b.label.hasPrefix($0) }
                }
                if !open.isEmpty { break }
                if look == 2 { app.swipeUp() }
                sleep(1)
            }
            if open.isEmpty { picture("no-way-out") }
            XCTAssertFalse(open.isEmpty, "no way out after \(way.suffix(6))")
            // What was tapped least comes first.
            let least = open.map { seen[$0.label] ?? 0 }.min() ?? 0
            guard let next = open.filter({ (seen[$0.label] ?? 0) == least }).randomElement(using: &dice) else { continue }
            let name = next.label
            seen[name, default: 0] += 1
            way.append(name)
            // Always the same button, and nothing comes of it: the person is stuck.
            if way.count >= 4, Set(way.suffix(4)).count == 1 {
                picture("stuck")
                XCTFail("stuck: nothing happens any more after \(way.suffix(8))")
            }
            next.tap()
            usleep(UInt32.random(in: 150...900, using: &dice) * 1000)
            let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
            if alert.exists { alert.buttons.element(boundBy: alert.buttons.count - 1).tap(); sleep(1) }
            if app.state != .runningForeground {
                // A link that is not on the list; an app that has ended is not there any more.
                XCTAssertNotEqual(app.state, .notRunning, "ended after \(way.suffix(6))")
                app.activate()
                sleep(1)
            }
            if step % 14 == 0 { picture("\(seed)-step-\(step)") }
        }
        print("WALK \(seed): \(way.joined(separator: " > "))")
        XCTAssertGreaterThan(seen.count, 8, "only these buttons were ever there: \(seen.keys.sorted())")
    }

    /// The one thing the app is for: the page with the text comes, and the way back leads to the start.
    func testTranslateOpensTheText() {
        launch(["-agreedLevel", "2"])
        app.buttons["Übersetzen"].firstMatch.tap()
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.waitForExistence(timeout: 4) { alert.buttons.element(boundBy: alert.buttons.count - 1).tap() }
        let agree = app.buttons["Zustimmen und übersetzen"].firstMatch
        if agree.waitForExistence(timeout: 3) { agree.tap() }
        if alert.waitForExistence(timeout: 4) { alert.buttons.element(boundBy: alert.buttons.count - 1).tap() }
        let end = app.buttons["Khutba beenden"].firstMatch
        XCTAssertTrue(end.waitForExistence(timeout: 15), "the page with the text did not come")
        XCTAssertFalse(app.buttons["Übersetzen"].firstMatch.exists, "the start screen is still there")
        picture("translate-opened")
    }

    /// For the eye: the rugs are there at once after a new start.
    func testRugsAreThereAfterANewStart() {
        launch(["-showState", "archive", "-archiveCount", "12"])
        app.buttons["Archiv"].tap()
        sleep(40)   // a debug build draws slowly
        picture("archive-drawn")
        app.terminate()
        launch([])
        app.buttons["Archiv"].tap()
        for n in 1...3 { picture("archive-again-\(n)") }
    }
}
