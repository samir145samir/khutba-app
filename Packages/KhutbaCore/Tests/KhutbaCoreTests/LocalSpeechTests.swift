import XCTest
@testable import KhutbaCore

final class LocalSpeechTests: XCTestCase {

    // MARK: Can the text be trusted?

    func testTrust() {
        func j(_ t: String, _ sure: Float = -0.1, tokens: Int = 20, sec: Double = 12) -> SpeechTrust.Verdict {
            SpeechTrust.judge(text: t, sure: sure, tokens: tokens, seconds: sec)
        }
        XCTAssertEqual(j("إن الحمد لله نحمده ونستعينه ونستغفره"), .good)
        XCTAssertEqual(j("", 0, tokens: 0), .good, "silence is not poor sound")
        XCTAssertEqual(j("إن الحمد لله", SpeechLimits.arabic.minSure - 0.01), .poor)
        XCTAssertEqual(j("إن الحمد لله", .nan), .poor)
        // The khutbah of Eid begins with nine takbirs.
        XCTAssertEqual(j(Array(repeating: "الله أكبر", count: 9).joined(separator: " ")), .good)
        XCTAssertEqual(j(Array(repeating: "إلى آخره", count: 5).joined(separator: " ")), .good)
        XCTAssertEqual(j("قال ثم " + Array(repeating: "إلى آخره", count: 6).joined(separator: " ")), .poor)
        XCTAssertEqual(j((0..<100).map { "كلمة\($0)" }.joined(separator: " ")), .poor, "100 words in 12 s")
    }

    /// Measured with the app's recogniser on fast speech (28 Dec 2026).
    func testAFastImamIsNotPoorSound() {
        func j(_ sure: Float, _ tokens: Int, _ sec: Double) -> SpeechTrust.Verdict {
            SpeechTrust.judge(text: "إن الحمد لله نحمده ونستعينه ونستغفره", sure: sure, tokens: tokens, seconds: sec)
        }
        XCTAssertEqual(j(-0.038, 179, 20.16), .good)   // 3 words a second
        XCTAssertEqual(j(-0.059, 203, 16.71), .good)   // 3.6 words a second
        XCTAssertEqual(j(-0.150, 169, 18.54), .good)   // the same in a small mosque
        XCTAssertEqual(j(-0.274, 139, 13.74), .poor, "fast and in a big hall: half the words are wrong")
        XCTAssertEqual(j(-0.274, 80, 13.74), .good, "at a calm pace as before")
        XCTAssertEqual(j(-0.05, 400, 22), .poor, "nobody speaks that fast")
    }

    func testRepeats() {
        XCTAssertEqual(SpeechTrust.repeats(["a", "b", "c"]), 1)
        XCTAssertEqual(SpeechTrust.repeats(["x", "a", "a", "a"]), 3)
        XCTAssertEqual(SpeechTrust.repeats(["a", "b", "a", "b", "a", "b", "c"]), 3)
        XCTAssertEqual(SpeechTrust.repeats([]), 1)
    }

    // MARK: Phone or server

    private func calm(_ p: inout LocalSpeechPolicy, _ now: TimeInterval) { p.update(hot: false, lowPower: false, behind: 0, now: now) }

    func testHeatGoesToTheServerAndBack() {
        var p = LocalSpeechPolicy(maySendSound: true)
        calm(&p, 0)
        XCTAssertEqual(p.way, .phone)
        p.update(hot: true, lowPower: false, behind: 0, now: 10)
        XCTAssertEqual(p.way, .server)
        XCTAssertEqual(p.trouble, .heat)
        calm(&p, 20)
        calm(&p, 130)
        XCTAssertEqual(p.way, .server, "not cool for two minutes yet")
        p.update(hot: true, lowPower: false, behind: 0, now: 135)   // hot again: counts from the start
        calm(&p, 140)
        calm(&p, 250)
        XCTAssertEqual(p.way, .server)
        calm(&p, 260)
        XCTAssertEqual(p.way, .phone)
        // The second time it stays with the server.
        p.update(hot: false, lowPower: false, behind: 21, now: 300)
        XCTAssertEqual(p.trouble, .slow)
        calm(&p, 310)
        calm(&p, 3_000)
        XCTAssertEqual(p.way, .server)
    }

    func testLowPowerModeAndErrors() {
        var p = LocalSpeechPolicy(maySendSound: true)
        p.update(hot: false, lowPower: true, behind: 0, now: 0)
        XCTAssertEqual(p.way, .server)
        var e = LocalSpeechPolicy(maySendSound: true)
        e.engineFailed()
        e.engineWorked()
        calm(&e, 10)
        calm(&e, 1_000)
        XCTAssertEqual(e.way, .server, "after an error the server writes until the end")
    }

    func testAPieceOfNormalLengthIsNotSlow() {
        var p = LocalSpeechPolicy(maySendSound: true)
        p.update(hot: false, lowPower: false, behind: LocalSpeechPolicy.maxBehind, now: 0)
        XCTAssertEqual(p.way, .phone)
    }

    func testWithoutTheServerNoWayLeadsThere() {
        var p = LocalSpeechPolicy(maySendSound: false)
        p.update(hot: true, lowPower: true, behind: 100, now: 0)
        XCTAssertEqual(p.way, .wait)
        calm(&p, 1)
        XCTAssertEqual(p.way, .phone)
        XCTAssertNil(p.trouble)
        p.update(hot: false, lowPower: true, behind: 0, now: 2)
        XCTAssertNil(p.trouble, "low power mode only makes it slower")
        p.update(hot: false, lowPower: false, behind: 25, now: 3)
        XCTAssertEqual(p.trouble, .slow)
        XCTAssertEqual(p.way, .phone)
        p.update(hot: false, lowPower: false, behind: 12, now: 4)
        XCTAssertEqual(p.trouble, .slow, "the notice must not flicker")
        p.update(hot: false, lowPower: false, behind: 5, now: 5)
        XCTAssertNil(p.trouble)
        p.engineFailed()
        XCTAssertEqual(p.way, .phone, "it keeps trying")
        calm(&p, 6)
        XCTAssertEqual(p.trouble, .error)
        p.engineWorked()
        XCTAssertNil(p.trouble)
    }

    // MARK: Consent

    func testConsent() {
        XCTAssertEqual(SendConsent.needed(phoneWrites: false, maySendSound: false), SendConsent.allSound)
        XCTAssertEqual(SendConsent.needed(phoneWrites: true, maySendSound: true), SendConsent.soundIfNeeded)
        XCTAssertEqual(SendConsent.needed(phoneWrites: true, maySendSound: false), SendConsent.textOnly)
        XCTAssertTrue(SendConsent.mustAsk(given: 0, needed: 1))
        XCTAssertTrue(SendConsent.mustAsk(given: 1, needed: 2))
        XCTAssertTrue(SendConsent.mustAsk(given: 2, needed: 3))
        XCTAssertFalse(SendConsent.mustAsk(given: 3, needed: 1))
        XCTAssertEqual(SendConsent.after(given: 3, agreedTo: 1), 3)
        XCTAssertEqual(SendConsent.after(given: 0, agreedTo: 2), 2)
        XCTAssertEqual(SendConsent.migrated(given: 0, oldYes: true), 3)
        XCTAssertEqual(SendConsent.migrated(given: 0, oldYes: false), 0)
        XCTAssertEqual(SendConsent.migrated(given: 1, oldYes: true), 1)
    }

    func testUnsureSoundRestsAfterABadConnection() {
        let t = Date()
        XCTAssertTrue(UploadPolicy.maySendUnsure(lastFailure: nil, now: t))
        XCTAssertFalse(UploadPolicy.maySendUnsure(lastFailure: t, now: t.addingTimeInterval(119)))
        XCTAssertTrue(UploadPolicy.maySendUnsure(lastFailure: t, now: t.addingTimeInterval(120)))
    }

    // MARK: Turkish

    func testRecitationInATurkishKhutbah() {
        XCTAssertTrue(Recitation.maybe(turkish: "", seconds: 12))
        XCTAssertTrue(Recitation.maybe(turkish: "Bismillahirrahmanirrahim.", seconds: 14))
        XCTAssertFalse(Recitation.maybe(turkish: "", seconds: 2))   // a pause, a cough
        XCTAssertFalse(Recitation.maybe(turkish: "Müslümanın Müslüman üzerinde hakkı vardır, selam vermek ve hastayı ziyaret etmek bunlardandır.", seconds: 7))
    }

    func testTurkishTrust() {
        func j(_ t: String, _ sure: Float, tokens: Int = 60, sec: Double = 15) -> SpeechTrust.Verdict {
            SpeechTrust.judge(text: t, sure: sure, tokens: tokens, seconds: sec, limits: .turkish)
        }
        let text = "Muhterem Müslümanlar, bugünkü hutbemiz komşuluk hakkındadır."
        XCTAssertEqual(j(text, -0.12), .good)
        XCTAssertEqual(j(text, -0.45), .good, "unsure, but one piece alone is no guess yet (for Arabic it would be)")
        XCTAssertEqual(j(text, -0.61), .poor)
        XCTAssertEqual(j(text, .nan), .poor)
        XCTAssertEqual(j("", 0, tokens: 0), .good, "silence is not poor sound")
        XCTAssertEqual(j(Array(repeating: "Allahu Ekber,", count: 9).joined(separator: " "), -0.1), .good, "Eid")
        XCTAssertEqual(j(Array(repeating: "Lâ ilâhe illallah.", count: 9).joined(separator: " "), -0.1), .good)
        XCTAssertEqual(j(Array(repeating: "Âmin.", count: 9).joined(separator: " "), -0.1), .good)
        XCTAssertEqual(j(Array(repeating: "Ve şöyle", count: 7).joined(separator: " "), -0.1), .poor, "the recogniser is stuck")
        XCTAssertEqual(j(text, -0.1, tokens: 300), .poor, "nobody speaks that fast")
    }

    func testTurkishWarningAndStop() {
        func run(_ sure: [Float]) -> [(Bool, Bool)] {
            var w = SoundWatch(.turkish)
            return sure.map { w.heard(sure: $0, words: 12, poor: $0 < SpeechLimits.turkish.minSure); return (w.unclear, w.hopeless) }
        }
        // Clear sound, and what warns for Arabic, is no reason to warn here.
        XCTAssertFalse(run([-0.05, -0.12, -0.18, -0.15, -0.2, -0.21, -0.19]).contains { $0.0 || $0.1 })
        // A hall: a warning after three pieces, the text goes on.
        let hall = run([-0.3, -0.25, -0.35, -0.28, -0.3, -0.33, -0.1, -0.12])
        XCTAssertEqual(hall.map(\.0), [false, false, true, true, true, true, true, false])
        XCTAssertFalse(hall.contains { $0.1 })
        // A dome: no text any more, until three pieces are better again.
        let dome = run([-0.5, -0.7, -0.6, -0.45, -0.55, -0.5, -0.3, -0.2, -0.1])
        XCTAssertEqual(dome.map(\.1), [false, false, true, true, true, true, true, false, false])
        XCTAssertEqual(dome.map(\.0), [false, false, true, true, true, true, true, true, true])
        // Two bad pieces between good ones are none.
        XCTAssertFalse(run([-0.3, -0.1, -0.35, -0.12, -0.1, -0.3, -0.15]).contains { $0.0 })
    }

    func testArabicNeverStopsByTheWatch() {
        var w = SoundWatch()
        for _ in 0..<20 { w.heard(sure: -0.29, words: 12, poor: false) }
        XCTAssertTrue(w.unclear)
        XCTAssertFalse(w.hopeless)
    }

    private func warned(_ sure: [Float]) -> [Bool] {
        var w = SoundWatch()
        return sure.map { w.heard(sure: $0, words: 12, poor: $0 < SpeechLimits.arabic.minSure); return w.unclear }
    }

    func testUnclearSoundWarnsAndClearSoundNever() {
        XCTAssertEqual(warned([-0.13, -0.15, -0.12, -0.09, -0.2]), [false, false, false, false, true])
        XCTAssertFalse(warned([-0.84, -0.05, -0.15, -0.08, -0.01, -0.33, -0.01, -0.02, -0.01]).contains(true), "25 December")
        XCTAssertEqual(warned([-0.2, -0.2, -0.2, -0.2, -0.2, -0.02, -0.02, -0.02]).suffix(3), [true, false, false])
        XCTAssertTrue(warned(Array(repeating: -.infinity, count: 5)).last!)
        var w = SoundWatch()
        for _ in 0..<9 { w.heard(sure: -0.2, words: 1, poor: false) }
        XCTAssertFalse(w.unclear, "single words say nothing")
    }

    /// The grey line: early words, then the finished piece, then the server's own.
    func testEarlyText() {
        var t = EarlyText()
        t.heard("ان الحمد")
        t.heard("ان الحمد لله")
        XCTAssertEqual(t.line, "ان الحمد لله")
        t.wrote("إن الحمد لله نحمده")
        XCTAssertEqual(t.line, "إن الحمد لله نحمده", "the finished piece replaces the early words")
        t.sends()
        t.heard("أما بعد")
        t.wrote("أما بعد فاتقوا")
        XCTAssertEqual(t.line, "إن الحمد لله نحمده أما بعد فاتقوا")
        t.answered()
        t.server(holds: "نحمده")
        t.answered()   // sentences and the rest arrive as two messages
        XCTAssertEqual(t.line, "نحمده أما بعد فاتقوا", "only the piece at the server is answered")
        t.sends(); t.answered(); t.server(holds: "")
        XCTAssertEqual(t.line, "")
        t.heard("شيء"); t.wrote("")
        XCTAssertEqual(t.line, "", "not understood after all")
        t.stopped(); t.answered()
        XCTAssertEqual(t.line, "")
    }

    func testEarlyTextIsDueAFewTimes() {
        var last = 0.0, times: [Double] = []
        for i in 1...220 { let s = Double(i) / 10; if EarlyText.due(seconds: s, last: last) { times.append(s) }; last = s }
        XCTAssertEqual(times, [4, 8, 14])
    }

    func testChunkerShowsTheUnfinishedPiece() {
        let c = SpeechChunker()
        XCTAssertTrue(c.append([Float](repeating: 0, count: 32_000)).isEmpty)
        XCTAssertEqual(c.unfinishedSeconds, 0, "nobody speaks")
        _ = c.append((0..<80_000).map { 0.3 * sin(Float($0) * 0.17) * (($0 / 1_600) % 5 == 4 ? 0.02 : 1) })
        XCTAssertGreaterThan(c.unfinishedSeconds, 4.5)
        XCTAssertEqual(Double(c.unfinished.count) / 16_000, c.unfinishedSeconds, accuracy: 0.01)
    }
}
