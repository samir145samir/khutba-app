import XCTest
@testable import KhutbaCore

final class PrayerStartTests: XCTestCase {
    func testEndOfTheKhutbah() {
        XCTAssertEqual(PrayerStart.sign(in: "اذكروا الله العظيم الجليل يذكركم، واشكروه على نعمه يزدكم. وَأَقِمِ الصَّلَاةَ."), .words)
        XCTAssertEqual(PrayerStart.sign(in: "واشكروه على نعمه يزدكم واقموا الصلاة"), .words)   // as it is misheard
        XCTAssertEqual(PrayerStart.sign(in: "وأقم الصلاة يرحمكم الله"), .words)
        XCTAssertEqual(PrayerStart.sign(in: "وأقم الصلاة. الله أكبر، الله أكبر."), .iqama)
    }

    /// Both phones in the mosque heard it like this on 1 January 2027.
    func testMisheardButTheIqamaFollows() {
        XCTAssertEqual(PrayerStart.sign(in: "وصلى الله وسلم على نبينا محمد، وآخر الصلاة. الله أكبر، الله أكبر. أشهد أن لا إله إلا الله."), .iqama)
        XCTAssertNil(PrayerStart.sign(in: "وصلى الله وسلم على نبينا محمد، وآخر الصلاة."))
    }

    func testIqama() {
        XCTAssertEqual(PrayerStart.sign(in: "حي على الصلاة حي على الفلاح قد قامت الصلاة قد قامت الصلاة الله أكبر الله أكبر"), .iqama)
    }

    func testTheSameWordsInTheMiddle() {
        for text in ["قال الله تعالى وأقم الصلاة لذكري", "يا بلال أقم الصلاة", "يا بلال أقم الصلاة أرحنا بها", "يا بني أقم الصلاة",
                     "فقال تعالى وأقيموا الصلاة وآتوا الزكاة", "عباد الله اتقوا الله"] {
            XCTAssertNil(PrayerStart.sign(in: text), text)
        }
        XCTAssertEqual(PrayerStart.sign(in: "وأقم الصلاة إن الصلاة تنهى عن الفحشاء والمنكر"), .spokenOn)
    }

    func testCallToPrayerIsNotTheEnd() {
        let call = ["الله أكبر الله أكبر الله أكبر الله أكبر", "أشهد أن لا إله إلا الله أشهد أن لا إله إلا الله",
                    "أشهد أن محمدا رسول الله أشهد أن محمدا رسول الله", "حي على الصلاة حي على الصلاة", "حي على الفلاح حي على الفلاح",
                    "الله أكبر الله أكبر لا إله إلا الله"]
        for n in 1...call.count { XCTAssertNil(PrayerStart.sign(in: call.prefix(n).joined(separator: " ")), "\(n)") }
    }
}
