import XCTest
@testable import KhutbaCore

final class QuranMatchTests: XCTestCase {
    let q = QuranIndex.shared

    func ids(_ text: String) -> [String] { q.match(text).map(\.id) }

    func testDatabaseComplete() {
        XCTAssertEqual(q.verses.count, 6236)
        XCTAssertEqual(q.verse(surah: 112, ayah: 1)?.surahName, "Al-Ikhlas")
    }

    func testTanweenIsWrittenWithSignsTheIPhoneCanDraw() {
        XCTAssertFalse(q.verses.contains { v in v.arabic.unicodeScalars.contains { [0x0656, 0x0657, 0x065E].contains($0.value) } })
        XCTAssertTrue(q.verse(surah: 2, ayah: 255)!.arabic.unicodeScalars.contains { $0.value == 0x064C })
    }

    func testBundledTranslations() {
        let v = q.verse(surah: 112, ayah: 1)!
        let de = q.translation(of: v, in: "de")
        XCTAssertTrue(de.isRequestedLanguage)
        XCTAssertTrue(de.text.contains("Allah"))
        XCTAssertTrue(q.translation(of: v, in: "tr").isRequestedLanguage)
        for lang in QuranIndex.sources.keys {
            XCTAssertTrue(q.translation(of: v, in: lang).isRequestedLanguage, lang)
        }
        // Polish: nobody has a verified translation we may use yet, so the English one is shown.
        XCTAssertFalse(q.translation(of: v, in: "pl").isRequestedLanguage)
        let fallback = q.translation(of: v, in: "xx")
        XCTAssertFalse(fallback.isRequestedLanguage)
        XCTAssertEqual(fallback.text, v.english)
    }

    func testAyatAlKursi() {
        XCTAssertEqual(ids("الله لا إله إلا هو الحي القيوم لا تأخذه سنة ولا نوم له ما في السماوات وما في الأرض"), ["2:255"])
    }

    func testIkhlasTwoVerses() {
        XCTAssertEqual(ids("قل هو الله أحد الله الصمد"), ["112:1", "112:2"])
    }

    func testKhutbahOpeningVerse() {
        XCTAssertEqual(ids("يا أيها الذين آمنوا اتقوا الله حق تقاته ولا تموتن إلا وأنتم مسلمون"), ["3:102"])
    }

    /// "In the name of Allah" before a verse does not add 27:30.
    func testNameOfAllahBeforeAVerse() {
        let start = "أعوذ بالله من الشيطان الرجيم بسم الله الرحمن الرحيم "
        XCTAssertEqual(ids(start + "ولا تقف ما ليس لك به علم إن السمع والبصر والفؤاد كل أولئك كان عنه مسؤولا"), ["17:36"])
        XCTAssertEqual(ids(start + "وإلى ربك فارغب"), [])
        XCTAssertEqual(ids("إنه من سليمان وإنه بسم الله الرحمن الرحيم"), ["27:30"])
    }

    func testSalawatVerse() {
        XCTAssertEqual(ids("إن الله وملائكته يصلون على النبي يا أيها الذين آمنوا صلوا عليه وسلموا تسليما"), ["33:56"])
    }

    func testFatihaSequence() {
        XCTAssertEqual(ids("الحمد لله رب العالمين الرحمن الرحيم مالك يوم الدين"), ["1:2", "1:3", "1:4"])
    }

    func testRecitationVerseByVerse() {
        // Al-Ghashiyah recited verse by verse; short verses need the context.
        let a = TranscriptAssembler(quran: q)
        for text in ["هل أتاك حديث الغاشية", "وجوه يومئذ خاشعة", "عاملة ناصبة", "تصلى نارا حامية"] {
            a.ingest([TranslatedSegment(arabic: text, english: "x", isQuran: true)])
        }
        let ids = a.items.compactMap { item -> String? in
            if case .quran(_, let vs) = item { return vs.map(\.id).joined(separator: ",") }
            return nil
        }
        XCTAssertEqual(ids, ["88:1", "88:2", "88:3", "88:4"])
    }

    func testVerseInPiecesShownOnce() {
        let a = TranscriptAssembler(quran: q)
        a.ingest([TranslatedSegment(arabic: "ما يعمر مساجد الله من آمن بالله واليوم الآخر وأقام الصلاة وآتى الزكاة ولم يخش إلا الله", english: "x", isQuran: true)])
        a.ingest([TranslatedSegment(arabic: "فعسى أولئك أن يكونوا من المهتدين", english: "y", isQuran: true)])
        XCTAssertEqual(a.items.count, 1)
    }

    /// Hadiths and dhikr that share words with a verse stay what they are.
    func testHadithIsNotShownAsVerse() {
        for text in ["من كان يؤمن بالله واليوم الآخر فليقل خيرا أو ليصمت",
                     "من كان يؤمن بالله واليوم الآخر فليكرم ضيفه",
                     "لا إله إلا الله وحده لا شريك له له الملك وله الحمد وهو على كل شيء قدير",
                     "أن تؤمن بالله وملائكته وكتبه ورسله واليوم الآخر وتؤمن بالقدر خيره وشره",
                     "بسم الله الذي لا يضر مع اسمه شيء في الأرض ولا في السماء وهو السميع العليم"] {
            for flagged in [false, true] {
                let a = TranscriptAssembler(quran: q)
                a.ingest([TranslatedSegment(arabic: text, english: "x", isQuran: flagged)])
                XCTAssertFalse(a.items.contains { if case .quran = $0 { return true } else { return false } }, text)
                XCTAssertEqual(a.items.count, 1, text)
            }
        }
    }

    /// Pieces of the Quran, cut and misheard: quran.js is tested with the same file.
    func testBrowserAndAppAnswerTheSame() throws {
        struct Case: Decodable { let text: String; let before: String; let flagged: Bool; let last: Int?; let verses: [String]; let share: Int }
        let url = try XCTUnwrap(Bundle.module.url(forResource: "search-cases", withExtension: "json"))
        for c in try JSONDecoder().decode([Case].self, from: Data(contentsOf: url)) {
            let r = q.find(c.text, before: c.before, last: c.last.map { .init(q: $0, ago: 1) }, flagged: c.flagged)
            XCTAssertEqual(r.verses.map(\.id), c.verses, c.text)
            XCTAssertEqual((r.share * 100).rounded(), Double(c.share), accuracy: 1, c.text)
        }
    }

    func testWordsOfSeveralVersesStayOpen() {
        XCTAssertEqual(ids("يا أيها الذين آمنوا اذكروا نعمة الله عليكم"), [])
        XCTAssertEqual(ids("له الملك وله الحمد وهو على كل شيء قدير"), [])
    }

    func testPartOfALongVerseIsStillFound() {
        XCTAssertEqual(ids("ولقد وصينا الذين أوتوا الكتاب من قبلكم وإياكم أن اتقوا الله"), ["4:131"])
        XCTAssertEqual(ids("إن أكرمكم عند الله أتقاكم إن الله عليم خبير"), ["49:13"])
    }

    func testOrdinarySpeechNoMatch() {
        XCTAssertEqual(ids("أيها الناس اتقوا الله في السر والعلن واعلموا أن الدنيا دار ممر وليست دار مقر"), [])
        XCTAssertEqual(ids("إن الحمد لله نحمده ونستعينه ونستغفره"), [])
    }
}

final class AssemblerTests: XCTestCase {

    func testRemainderStaysPending() {
        let a = TranscriptAssembler(quran: .shared)
        let req = a.add(transcript: "أيها الناس اتقوا الله. واعلموا أن")!
        XCTAssertFalse(req.flush)
        a.apply(TranslateResponse(segments: [TranslatedSegment(arabic: "أيها الناس اتقوا الله.",
                                                               english: "O people, fear Allah.",
                                                               isQuran: false)],
                                  remainder: "واعلموا أن"), for: req)
        XCTAssertEqual(a.items.count, 1)
        XCTAssertEqual(a.pending, "واعلموا أن")
    }

    func testTextArrivingDuringRequestIsKept() {
        let a = TranscriptAssembler(quran: .shared)
        let req = a.add(transcript: "جملة أولى")!
        _ = a.add(transcript: "جملة ثانية")
        a.apply(TranslateResponse(segments: [TranslatedSegment(arabic: "جملة أولى", english: "First.", isQuran: false)],
                                  remainder: ""), for: req)
        XCTAssertEqual(a.pending, "جملة ثانية")
    }

    func testQuranSegmentBecomesVerifiedCard() {
        let a = TranscriptAssembler(quran: .shared)
        let req = a.add(transcript: "قل هو الله أحد")!
        let new = a.apply(TranslateResponse(segments: [TranslatedSegment(arabic: "قل هو الله أحد",
                                                                         english: "Say he is God, one",
                                                                         isQuran: true)],
                                            remainder: ""), for: req)
        guard case .quran(_, let verses) = new.first else { return XCTFail("expected Quran card") }
        XCTAssertEqual(verses.first?.id, "112:1")
    }

    func testServerSegmentsAndBacklog() {
        let a = TranscriptAssembler(quran: .shared)
        a.replaceAll(with: [TranslatedSegment(arabic: "اتقوا الله", english: "Fear Allah.", isQuran: false)],
                     pending: "و")
        let new = a.ingest([TranslatedSegment(arabic: "قل هو الله أحد", english: "x", isQuran: true)])
        XCTAssertEqual(a.items.count, 2)
        guard case .quran = new.first else { return XCTFail("expected Quran card") }
        XCTAssertEqual(a.pending, "و")
    }

    private func said(_ arabic: String, _ english: String = "x") -> TranslatedSegment {
        TranslatedSegment(arabic: arabic, english: english, isQuran: false)
    }

    func testWhatComesTogetherIsOneBlock() {
        let a = TranscriptAssembler(quran: .shared)
        a.ingest([said("جملة أولى"), said("جملة ثانية")])
        a.ingest([])
        a.ingest([said("جملة ثالثة")])
        XCTAssertEqual(a.blocks, [0, 2])
        a.reset()
        XCTAssertEqual(a.blocks, [])
    }

    func testBlocksSurviveReconnectAndNewLanguage() {
        let a = TranscriptAssembler(quran: .shared)
        a.ingest([said("جملة أولى"), said("جملة ثانية")])
        a.ingest([said("جملة ثالثة")])
        a.replaceAll(with: [said("جملة أولى", "y"), said("جملة ثانية", "y"), said("جملة ثالثة", "y")], pending: "")
        XCTAssertEqual(a.blocks, [0, 2])
        a.replaceAll(with: ["جملة أولى", "جملة ثانية", "جملة ثالثة", "جملة رابعة", "جملة خامسة"].map { said($0) }, pending: "")
        XCTAssertEqual(a.blocks, [0, 2, 3])
        // Another khutbah: nothing to go on from.
        a.replaceAll(with: [said("بداية"), said("جملة أخرى")], pending: "")
        XCTAssertEqual(a.blocks, [0])
    }

    func testOldPendingForcesFlush() {
        let a = TranscriptAssembler(quran: .shared)
        let t0 = Date()
        _ = a.add(transcript: "بداية", now: t0)
        let req = a.add(transcript: "جملة طويلة لم تنته", now: t0.addingTimeInterval(40))!
        XCTAssertTrue(req.flush)
    }
}

final class UploadPolicyTests: XCTestCase {

    func testServerErrorIsRetriedThenGivenUp() {
        XCTAssertEqual(UploadPolicy.retryDelay(after: .status(502), attempt: 1, age: 0), 1)
        XCTAssertEqual(UploadPolicy.retryDelay(after: .status(429), attempt: 2, age: 1), 2)
        XCTAssertNil(UploadPolicy.retryDelay(after: .status(502), attempt: 12, age: 91))
    }

    func testOfflineWaitsForTheNetwork() {
        XCTAssertEqual(UploadPolicy.retryDelay(after: .network, attempt: 30, age: 300), 10)
        XCTAssertNil(UploadPolicy.retryDelay(after: .network, attempt: 90, age: 601))
    }

    func testHopelessCasesAreNotRetried() {
        XCTAssertNil(UploadPolicy.retryDelay(after: .limitReached, attempt: 1, age: 0))
        XCTAssertNil(UploadPolicy.retryDelay(after: .status(413), attempt: 1, age: 0))
    }
}

final class ChunkerTests: XCTestCase {

    func tone(_ seconds: Double, amp: Float = 0.2) -> [Float] {
        (0..<Int(seconds * 16_000)).map { amp * sin(Float($0) * 0.05) }
    }
    /// Speech-like signal: syllables with short quieter dips between them.
    func speech(_ seconds: Double) -> [Float] {
        var out: [Float] = []
        while Double(out.count) < seconds * 16_000 {
            out += tone(0.4, amp: 0.25)
            out += tone(0.1, amp: 0.03)
        }
        return Array(out.prefix(Int(seconds * 16_000)))
    }
    func silence(_ seconds: Double) -> [Float] { [Float](repeating: 0, count: Int(seconds * 16_000)) }

    func testCutsAtPauseAfterMinimum() {
        let c = SpeechChunker()
        var chunks = c.append(silence(0.5) + speech(11))
        XCTAssertTrue(chunks.isEmpty)
        chunks = c.append(silence(1))
        XCTAssertEqual(chunks.count, 1)
        let len = Double(chunks[0].count) / 16_000
        XCTAssertGreaterThan(len, 10)
    }

    func testHardCutAtMaximum() {
        let c = SpeechChunker()
        let chunks = c.append(speech(30))
        XCTAssertEqual(chunks.count, 1)
    }

    /// Regression: long continuous speech must not be mistaken for silence.
    func testLongContinuousSpeechIsKept() {
        let c = SpeechChunker()
        var speech: [Float] = []
        for i in 0..<120 { // 2 minutes of "words": 0.5 s loud, 0.1 s quieter dip
            speech += tone(0.5, amp: 0.25 + 0.05 * Float(i % 3))
            speech += tone(0.1, amp: 0.02)
        }
        var chunks = c.append(speech)
        XCTAssertGreaterThan(chunks.count, 2)
        // No pause: every cut is in a dip between two words.
        for x in chunks { XCTAssertLessThan(x.suffix(300).map(abs).max()!, 0.05) }
        if let rest = c.flush() { chunks.append(rest) }
        XCTAssertEqual(Array(chunks.joined()), speech, "nothing lost, nothing twice")
    }

    /// A TV across the room: quiet, but every word counts.
    func testQuietSpeechIsKept() {
        let c = SpeechChunker()
        var speech: [Float] = []
        for _ in 0..<100 { speech += tone(0.5, amp: 0.0014) + tone(0.1, amp: 0.0001) }
        var chunks = c.append(speech)
        if let rest = c.flush() { chunks.append(rest) }
        XCTAssertEqual(Array(chunks.joined()), speech)
    }

    /// An empty room at different loudness: steady noise is not speech.
    func testSteadyNoiseIsNotSent() {
        for amp: Float in [0.0001, 0.001, 0.01] {
            var seed: UInt64 = 1
            let c = SpeechChunker(), noise = (0..<16_000 * 40).map { _ -> Float in
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return (Float(seed >> 40) / Float(1 << 23) - 1) * amp
            }
            XCTAssertTrue(c.append(noise).isEmpty, "\(amp)")
        }
    }

    func testSilenceIsNotSent() {
        let c = SpeechChunker()
        XCTAssertTrue(c.append(silence(30)).isEmpty)
        XCTAssertNil(c.flush())
    }

    func testWavHeader() {
        let d = WAVEncoder.encode([0, 0.5, -0.5])
        XCTAssertEqual(d.count, 44 + 6)
        XCTAssertEqual(String(data: d.prefix(4), encoding: .ascii), "RIFF")
    }

    func testRetentionCategories() {
        let utc = TimeZone(identifier: "UTC")!
        func d(_ s: String) -> Date { ISO8601DateFormatter().date(from: s + "T12:00:00Z")! }
        let friday = d("2026-12-25")
        XCTAssertEqual(Retention.category(lastActive: nil, now: friday, timeZone: utc), "new")
        XCTAssertEqual(Retention.category(lastActive: d("2026-12-21"), now: friday, timeZone: utc), "same_week")
        XCTAssertEqual(Retention.category(lastActive: d("2026-12-18"), now: friday, timeZone: utc), "last_week")
        XCTAssertEqual(Retention.category(lastActive: d("2026-12-04"), now: friday, timeZone: utc), "2_4_weeks")
        XCTAssertEqual(Retention.category(lastActive: d("2026-10-02"), now: friday, timeZone: utc), "lapsed")
        // Over New Year (ISO week 53 / week 1).
        XCTAssertEqual(Retention.category(lastActive: d("2026-12-31"), now: d("2027-01-08"), timeZone: utc), "last_week")
    }

    // MARK: End of the recording

    func testRecordingEndsByItself() {
        func r(_ rec: Double, _ silent: Double, _ moved: Double? = nil, _ walked: Bool = false, heard: Bool = true) -> AutoStop.Reason? {
            AutoStop.reason(recordedFor: rec, silentFor: silent, heardWords: heard, movedMeters: moved, walkedAway: walked)
        }
        XCTAssertNil(r(40 * 60, 9 * 60, 120))
        XCTAssertEqual(r(40 * 60, 10 * 60), .silence)
        XCTAssertEqual(r(40 * 60, 0, 400), .left)
        XCTAssertEqual(r(40 * 60, 0, nil, true), .left)
        XCTAssertNil(r(89 * 60, 0))
        XCTAssertEqual(r(90 * 60, 0), .tooLong)
        // Tapped long before the imam begins: keeps waiting.
        XCTAssertNil(r(30 * 60, 30 * 60, heard: false))
        XCTAssertEqual(r(46 * 60, 46 * 60, heard: false), .silence)
    }

    func testWalkingAwayIsNoticedButPrayerIsNot() {
        var rng = SystemRandomNumberGenerator()
        func minutes(_ n: Double, _ d: inout WalkDetector, _ f: (Int) -> Double) -> Bool {
            var hit = false
            for i in 0..<Int(n * 600) { if d.add(f(i)) { hit = true } }
            return hit
        }
        var lying = WalkDetector()
        XCTAssertFalse(minutes(45, &lying) { _ in 1 + Double.random(in: -0.02...0.02, using: &rng) })
        // Prayer in a pocket: a few seconds of bowing and standing up, then still.
        var prayer = WalkDetector()
        XCTAssertFalse(minutes(20, &prayer) { i in i % 300 < 40 ? 1 + 0.5 * sin(Double(i)) : 1 })
        // Two minutes to another place in the mosque.
        var moving = WalkDetector()
        XCTAssertFalse(minutes(2, &moving) { i in 1 + 0.35 * sin(Double(i) * 1.2) })
        XCTAssertFalse(minutes(10, &moving) { _ in 1 })
        var home = WalkDetector()
        XCTAssertTrue(minutes(4, &home) { i in 1 + 0.35 * sin(Double(i) * 1.2) })
    }

    // MARK: Sound kept for a takeover

    func testBufferGivesExactlyWhatIsMissing() {
        var b = SoundBuffer(rate: 100)
        for s in 0..<200 { b.add([Float](repeating: Float(s), count: 100), keep: SoundBuffer.backupSeconds) }
        XCTAssertLessThanOrEqual(b.samples.count, 5_000)
        XCTAssertGreaterThanOrEqual(b.samples.count, 4_500)
        var c = b
        let all = c.take(gapSeconds: nil)
        XCTAssertEqual(all.count, b.samples.count)
        XCTAssertTrue(c.samples.isEmpty)
        let gap = b.take(gapSeconds: 10)
        XCTAssertEqual(gap.count, 1_300)          // 10 s missing + 3 s margin
        XCTAssertEqual(gap.last, 199)
        XCTAssertEqual(gap.first, 187)
    }
}
