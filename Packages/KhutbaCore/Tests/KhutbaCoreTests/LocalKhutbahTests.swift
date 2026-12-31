import XCTest
@testable import KhutbaCore

/// Private test build. Expected values: the scripts of the measurement of 31 Dec 2026.
final class LocalKhutbahTests: XCTestCase {
    private func show(_ parts: [VerseCutter.Part]) -> [String] {
        parts.map { p in
            switch p {
            case .text(let t): return t
            case .verses(let v, let partly): return v.map(\.id).joined(separator: ",") + (partly ? " partly" : "")
            }
        }
    }

    func testVersesAreCutOut() {
        var c = VerseCutter(quran: .shared)
        XCTAssertEqual(show(c.parts("أيها المسلمون إن الله مع من صبر واحتسب قال تعالى يا أيها الذين آمنوا استعينوا بالصبر والصلاة إن الله مع الصابرين فاصبروا على البلاء")),
                       ["أيها المسلمون إن الله مع من صبر واحتسب قال تعالى", "2:153", "فاصبروا على البلاء"])
        XCTAssertEqual(show(c.parts("وتأملوا رحمكم الله في فضل العلم قال تعالى وقل رب زدني علما فاطلبوا العلم النافع")),
                       ["وتأملوا رحمكم الله في فضل العلم قال تعالى وقل رب زدني علما", "20:114 partly", "فاطلبوا العلم النافع"])
        XCTAssertEqual(show(c.parts("ونحن اليوم نتحدث عن حق الجار وعن الكلمة الطيبة في البيت")), ["ونحن اليوم نتحدث عن حق الجار وعن الكلمة الطيبة في البيت"])
        XCTAssertEqual(show(c.parts("")), [])
    }

    func testRepeatedVerseIsShownAgain() {
        var c = VerseCutter(quran: .shared)
        let verse = "يا أيها الذين آمنوا استعينوا بالصبر والصلاة إن الله مع الصابرين"
        XCTAssertEqual(show(c.parts("قال تعالى " + verse)), ["قال تعالى", "2:153"])
        XCTAssertEqual(show(c.parts("ثم قال مرة أخرى " + verse)), ["ثم قال مرة أخرى", "2:153"])
    }

    func testVerseInTwoHalvesIsShownOnce() {
        var c = VerseCutter(quran: .shared)
        let first = "قال تعالى يا أيها الذين آمنوا أطيعوا الله وأطيعوا الرسول وأولي الأمر منكم"
        XCTAssertEqual(show(c.parts(first)), [first, "4:59 partly"])
        XCTAssertEqual(show(c.parts("فإن تنازعتم في شيء فردوه إلى الله والرسول إن كنتم تؤمنون بالله واليوم الآخر ذلك خير وأحسن تأويلا")), [])
        // A few words of it once more: they are translated, not hidden.
        let again = "أيها الناس " + first + " فأطيعوا ربكم في السر والعلن"
        XCTAssertEqual(show(c.parts(again)), [again])
    }

    func testUnfinishedAnswer() {
        XCTAssertEqual(PhonePrompt.soFar("Un"), "")
        XCTAssertEqual(PhonePrompt.soFar("Unser Pro"), "Unser Pro")
        XCTAssertEqual(PhonePrompt.soFar("Unter Berücksichtigung der bereitgestellten Hintergrundinformationen:"), "")
        XCTAssertEqual(PhonePrompt.soFar("Unter Berücksichtigung der bereitgestellten Hintergrundinformationen:\n\nUnd sp"), "Und sp")
    }

    func testRequestIsTheMeasuredOne() {
        XCTAssertEqual(PhonePrompt.german("فاحرصوا رحمكم الله على حسن الخلق وبالصبر والتقوى، أما بعد", before: ["أيها الناس"]),
                       "[Background Information]\nأيها الناس\n\nReference the following translations:\nرحمكم الله translates to möge Allah sich eurer erbarmen\nحسن الخلق translates to guter Charakter\nأما بعد translates to Nun denn\nوالتقوى translates to Gottesfurcht\nوبالصبر translates to Geduld\n\nPlease translate the following text into German, taking the provided background information into consideration.\n\n[Source Text]\nفاحرصوا رحمكم الله على حسن الخلق وبالصبر والتقوى، أما بعد")
        XCTAssertEqual(PhonePrompt.clean("Unter Berücksichtigung der bereitgestellten Hintergrundinformationen:\n\nUnd sprich."), "Und sprich.")
    }
}
