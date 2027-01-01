import XCTest
@testable import KhutbaCore

final class OutboxTests: XCTestCase {
    private func piece(_ id: String, _ text: String) -> WrittenPiece { WrittenPiece(id: id, text: text, seconds: 20, at: Date(timeIntervalSince1970: 0)) }
    private func box(_ pieces: WrittenPiece...) -> Outbox {
        var b = Outbox(started: Date(timeIntervalSince1970: 0), source: "ar", language: "de")
        pieces.forEach { b.add($0) }
        return b
    }

    func testWhatNeverReachedTheServerStays() {
        var b = box(piece("a", "one two"), piece("b", "three four"), piece("c", "five"))
        b.sent("a")
        b.translated(except: "")
        XCTAssertEqual(b.pieces.map(\.id), ["b", "c"])
        XCTAssertFalse(b.awaitsAnswer)
    }

    func testWordsTheServerHoldsBackStay() {
        var b = box(piece("a", "one two"), piece("b", "three four"), piece("c", "five six"))
        ["a", "b", "c"].forEach { b.sent($0) }
        b.translated(except: "four five six")
        XCTAssertEqual(b.pieces.map(\.id), ["b", "c"])
        XCTAssertTrue(b.awaitsAnswer)
        b.translated(except: "")
        XCTAssertTrue(b.pieces.isEmpty)
    }

    func testUnknownAndDroppedPieces() {
        var b = box(piece("a", "one"))
        b.sent("x")
        XCTAssertFalse(b.awaitsAnswer)
        b.sent("a"); b.drop("a")
        XCTAssertTrue(b.pieces.isEmpty)
        XCTAssertFalse(b.awaitsAnswer)
    }

    func testSurvivesTheFile() throws {
        var b = box(piece("a", "one"), piece("b", "two"))
        b.archive = "s-k"; b.sent("a")
        XCTAssertEqual(try JSONDecoder().decode(Outbox.self, from: JSONEncoder().encode(b)), b)
    }

    func testHandingInAlwaysComesToAnEnd() {
        var waiting = (0..<10).map { piece("\($0)", "w\($0)") }, seen: [String] = [], rounds = 0
        while !waiting.isEmpty && rounds < 50 {
            rounds += 1
            let n = LateBatch.count(waiting), final = n == waiting.count
            var words = waiting.prefix(n).flatMap { $0.text.split(separator: " ").map(String.init) }
            let rest = final ? "" : words.removeLast()
            seen += words
            waiting = LateBatch.after(waiting, taken: n, rest: rest)
        }
        XCTAssertEqual(seen, (0..<10).map { "w\($0)" })
    }
}
