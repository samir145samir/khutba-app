import XCTest
@testable import KhutbaCore

/// Private test build. Expected values: the scripts of the measurement of 31 Dec 2026.
final class LocalKhutbahTests: XCTestCase {
    private func show(_ parts: [VerseCutter.Part]) -> [String] {
        parts.map { p in
            switch p {
            case .text(let t): return t
            case .verses(let v): return v.map(\.id).joined(separator: ",")
            }
        }
    }

    func testVersesAreCutOut() {
        var c = VerseCutter(quran: .shared)
        XCTAssertEqual(show(c.parts("أيها المسلمون إن الله مع من صبر واحتسب قال تعالى يا أيها الذين آمنوا استعينوا بالصبر والصلاة إن الله مع الصابرين فاصبروا على البلاء")),
                       ["أيها المسلمون إن الله مع من صبر واحتسب قال تعالى", "2:153", "فاصبروا على البلاء"])
        XCTAssertEqual(show(c.parts("وتأملوا رحمكم الله في فضل العلم قال تعالى وقل رب زدني علما فاطلبوا العلم النافع")),
                       ["وتأملوا رحمكم الله في فضل العلم قال تعالى وقل رب زدني علما", "20:114", "فاطلبوا العلم النافع"])
        XCTAssertEqual(show(c.parts("ونحن اليوم نتحدث عن حق الجار وعن الكلمة الطيبة في البيت")), ["ونحن اليوم نتحدث عن حق الجار وعن الكلمة الطيبة في البيت"])
        XCTAssertEqual(show(c.parts("")), [])
    }

    func testRequestIsTheMeasuredOne() {
        XCTAssertEqual(PhonePrompt.german("فاحرصوا رحمكم الله على حسن الخلق وبالصبر والتقوى، أما بعد", before: ["أيها الناس"]),
                       "[Background Information]\nأيها الناس\n\nReference the following translations:\nرحمكم الله translates to möge Allah sich eurer erbarmen\nحسن الخلق translates to guter Charakter\nأما بعد translates to Nun denn\nوالتقوى translates to Gottesfurcht\nوبالصبر translates to Geduld\n\nPlease translate the following text into German, taking the provided background information into consideration.\n\n[Source Text]\nفاحرصوا رحمكم الله على حسن الخلق وبالصبر والتقوى، أما بعد")
        XCTAssertEqual(PhonePrompt.clean("Unter Berücksichtigung der bereitgestellten Hintergrundinformationen:\n\nUnd sprich."), "Und sprich.")
    }
}
