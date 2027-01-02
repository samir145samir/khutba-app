import XCTest

/// Opens a page in Safari and swipes like a finger: down to the end, up again, back and forth.
/// The page itself measures (probe.js); this only swipes and takes pictures.
final class ScrollTests: XCTestCase {
    private let server = "http://127.0.0.1:8080"
    private let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
    private var pictures = 0

    private func ask(_ path: String) -> [String: Any] {
        let data = URL(string: server + path).flatMap { try? Data(contentsOf: $0) } ?? Data()
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }
    private var state: [String: Any] { ask("/__state") }
    private func number(_ key: String) -> Int { state[key] as? Int ?? 0 }

    private func picture(_ name: String) {
        pictures += 1
        var r = URLRequest(url: URL(string: server + String(format: "/__shot?name=%02d-", pictures) + name)!)
        r.httpMethod = "POST"
        let done = expectation(description: "picture")
        URLSession.shared.uploadTask(with: r, from: XCUIScreen.main.screenshot().pngRepresentation) { _, _, _ in done.fulfill() }.resume()
        wait(for: [done], timeout: 20)
    }

    private enum Speed: CGFloat { case slow = 500, normal = 1500, fast = 3500 }

    /// One finger, from and to in parts of the screen. "down" means: further down in the page.
    private func swipe(_ way: String, _ speed: Speed, x: CGFloat = 0.5, to: CGFloat? = nil, note: String = "") {
        _ = ask("/__mark?name=\(way)-\(speed)\(note)")
        let low: CGFloat = 0.76, high: CGFloat = 0.3
        let a = safari.coordinate(withNormalizedOffset: CGVector(dx: x, dy: way == "down" ? low : high))
        let b = safari.coordinate(withNormalizedOffset: CGVector(dx: to ?? x, dy: way == "down" ? high : low))
        a.press(forDuration: 0.02, thenDragTo: b, withVelocity: XCUIGestureVelocity(rawValue: speed.rawValue), thenHoldForDuration: 0)
    }

    private func flicks(_ name: String, _ ways: String) {
        let size = safari.frame.size
        _ = ask("/__mark?name=\(name)")
        let done = flick(ways.map { [0.55, $0 == "d" ? 0.76 : 0.35, $0 == "d" ? 0.35 : 0.76].enumerated().map { NSNumber(value: $1 * Double($0 == 0 ? size.width : size.height)) } }, 0.5)
        XCTAssertTrue(done, "no quick swipes with this Xcode")
    }

    /// Waits until the page stands still.
    private func rest() {
        var last = -1
        for _ in 0..<20 { usleep(600_000); let y = number("y"); if y == last { return }; last = y }
    }

    func testScroll() {
        continueAfterFailure = false
        let path = ProcessInfo.processInfo.environment["PAGE"] ?? "/"
        XCUIDevice.shared.system.open(URL(string: server + path)!)
        for i in 0..<60 where state["ready"] as? Bool != true {
            sleep(2)
            // What a fresh Safari may ask first.
            if i % 5 == 4 { for b in ["Continue", "Not Now", "Close"] where safari.buttons[b].exists { safari.buttons[b].tap() } }
        }
        XCTAssertEqual(state["ready"] as? Bool, true, "the page did not open")
        sleep(6)
        picture("top")

        // A slow finger on the first screen.
        for _ in 0..<3 { swipe("down", .slow) }
        picture("after-slow")
        // At the top one more would load the page again.
        for _ in 0..<4 where number("y") > 60 { swipe("up", .slow) }
        rest()

        // Down to the end, then up to the top.
        for way in ["down", "up"] {
            let whole = max(number("max"), 1)
            var next = 1
            for i in 0..<60 {
                swipe(way, [.normal, .fast, .normal][i % 3], x: [0.5, 0.7, 0.3][i % 3])
                let y = number("y"), gone = way == "down" ? y : whole - y
                if gone * 7 >= whole * next { picture("\(way)-\(y)"); next = gone * 7 / whole + 1 }
                if way == "down" ? y >= number("max") - 3 : y <= 3 { break }
            }
            rest()
            picture(way == "down" ? "end" : "top-again")
        }

        // A hasty finger: it does not wait until the page stands still. The bars of Safari come and go.
        for start in [0, number("max") / 2] {
            _ = ask("/__goto?y=\(start)")
            rest()
            for (name, ways) in [("flicks-down", "dddddd"), ("flicks-up", "uuuuu"), ("flicks-turn", "dudududu")] {
                flicks(name, ways)
                picture("\(name)-from-\(start)")
                rest()
            }
        }

        // Up and down on a row that scrolls sideways, straight and a little aslant.
        if let row = (state["strips"] as? [[String: Any]])?.first, let top = row["top"] as? Int, let height = row["height"] as? Int {
            for (note, to) in [("-row", CGFloat(0.5)), ("-row-aslant", 0.72)] {
                _ = ask("/__goto?y=\(top + height / 2 - number("h") / 2)")
                rest()
                if note == "-row" { picture("row") }
                swipe("down", .normal, to: to, note: note); rest()
                swipe("up", .normal, to: to, note: note); rest()
                swipe("up", .normal, to: to, note: note); rest()
            }
            picture("row-after")
        }
        rest()
    }
}
