import XCTest
@testable import KhutbaCore

final class SoundLevelTests: XCTestCase {

    /// A tone with this loudness (root mean square).
    private func tone(_ level: Float, seconds: Double = 2) -> [Float] {
        (0..<Int(seconds * 16_000)).map { level * Float(2).squareRoot() * sin(Float($0) * 2 * .pi * 200 / 16_000) }
    }

    func testQuietSpeechIsRaisedToTheTarget() {
        let out = SoundLevel.raised(tone(0.005))
        let level = (out.reduce(Float(0)) { $0 + $1 * $1 } / Float(out.count)).squareRoot()
        XCTAssertEqual(level, SoundLevel.target, accuracy: 0.005)
    }

    func testLoudSoundStaysExactlyTheSame() {
        let loud = tone(0.2)
        XCTAssertEqual(SoundLevel.raised(loud), loud)
    }

    func testThereIsALimit() {
        XCTAssertEqual(SoundLevel.gain(tone(0.0001)), SoundLevel.most)
    }

    /// Somebody knocks on the phone: the quiet voice is raised all the same, and nothing is beyond 1.
    func testAKnockDoesNotDecide() {
        var sound = tone(0.005)
        for i in 8_000..<8_800 { sound[i] = 0.9 }
        XCTAssertGreaterThan(SoundLevel.gain(sound), 15)
        XCTAssertLessThanOrEqual(SoundLevel.raised(sound).map(abs).max()!, 1)
    }

    func testNothingAndSilence() {
        XCTAssertEqual(SoundLevel.raised([]), [])
        let short = [Float](repeating: 0.001, count: 100), silence = [Float](repeating: 0, count: 16_000)
        XCTAssertEqual(SoundLevel.raised(short), short)
        XCTAssertEqual(SoundLevel.raised(silence), silence)
        XCTAssertEqual(SoundLevel.gain([Float](repeating: .nan, count: 960)), 1)
    }
}
