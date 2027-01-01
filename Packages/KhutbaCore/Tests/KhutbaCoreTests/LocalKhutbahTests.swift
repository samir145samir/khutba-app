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

    func testTwoWordsOfTheNextVerseAreNoSentence() {
        var c = VerseCutter(quran: .shared)
        XCTAssertEqual(show(c.parts("قال تعالى وجعلني مباركا أين ما كنت وأوصاني بالصلاة والزكاة ما دمت حيا وبرا بوالدتي")), ["قال تعالى", "19:31"])
        // The imam goes on: now the verse is shown.
        XCTAssertEqual(show(c.parts("ولم يجعلني جبارا شقيا")), ["19:32"])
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

    // MARK: Known sentences. Expected values: the same rules in Python, run over 29 khutbahs.

    private func fixed(_ text: String) -> [String] {
        FormulaCutter.shared.parts(text).map { p in
            switch p {
            case .text(let t): return t
            case .fixed(let arabic, let german): return "#" + arabic + "#" + german
            }
        }
    }

    func testKnownSentencesGetTheirFixedTranslation() {
        XCTAssertEqual(FormulaCutter.shared.count, 63)
        XCTAssertEqual(fixed("حي على الصلاة. حي على الصلاة. حي على الفلاح"),
                       ["#حي على الصلاة. حي على الصلاة. حي على الفلاح#Kommt zum Gebet. Kommt zum Gebet. Kommt zum Erfolg."])
        // Heard in one word, and without the word for "not": the sense is known.
        XCTAssertEqual(fixed("شهادة عبده وابن عبده وابن أمته، ومن لغنى به طرفة عين عن رحمته"),
                       ["#شهادة عبده وابن عبده وابن أمته، ومن لغنى به طرفة عين عن رحمته#So bezeugt es Sein Diener, der Sohn Seines Dieners und der Sohn Seiner Dienerin, der keinen Augenblick ohne Seine Barmherzigkeit auskommt."])
        XCTAssertEqual(fixed("الحمد لله الذي أنعم علينا وأشهد أن لا إله إلا الله وأشهد أن سيدنا محمدا رسول الله"),
                       ["الحمد لله الذي أنعم علينا", "#وأشهد أن لا إله إلا الله#Und ich bezeuge, dass es keinen Gott gibt außer Allah.", "وأشهد أن سيدنا محمدا رسول الله"])
        // One letter heard wrong in a long one.
        XCTAssertEqual(fixed("اللهم اقسم لنا من خشيتكم ما تحول به بيننا وبين معصيتك").map { $0.hasPrefix("#") }, [true])
    }

    func testPartsOfSentencesAreLeftToTheModel() {
        for text in ["من قال لا إله إلا الله دخل الجنة", "أين قلوبنا من قول سبحان الله والله أكبر", "قال الله تعالى وأقم الصلاة لذكري",
                     "فإذا سمعتم المؤذن يقول حي على الصلاة فأجيبوا", "وأشهد أن لا إله إلا الله وحده", ""] {
            XCTAssertEqual(fixed(text), text.isEmpty ? [] : [text])
        }
    }

    // MARK: Known hadiths. Expected values: the same rules in Python.

    /// "§number§Arabic§[marked German]", else the text itself.
    private func hadiths(_ text: String, before: String = "") -> [String] {
        HadithCutter.shared.parts(text, before: before).map { p in
            switch p {
            case .text(let t): return t
            case .hadith(let h, let arabic, let said):
                let letters = Array(h.german.unicodeScalars)
                return "§\(h.id)§" + arabic + "§" + said.map { "[" + String(String.UnicodeScalarView(letters[$0])) + "]" }.joined()
            }
        }
    }

    func testKnownHadithIsFoundAndMarked() {
        XCTAssertEqual(HadithCutter.shared.count, 622)
        XCTAssertEqual(HadithCutter.shared.hadith(4801)?.source, "Sahih Muslim 2699")
        XCTAssertEqual(HadithCutter.shared.hadith(3355)?.source, "al-Bukhari 7320, Muslim 2669")
        XCTAssertEqual(hadiths("أيها الناس قال رسول الله صلى الله عليه وسلم: من نفس عن مؤمن كربة من كرب الدنيا، نفس الله عنه كربة من كرب يوم القيامة، ومن يسر على معسر، يسر الله عليه في الدنيا والآخرة. فاتقوا الله عباد الله"),
                       ["أيها الناس قال رسول الله صلى الله عليه وسلم:", "§4801§من نفس عن مؤمن كربة من كرب الدنيا، نفس الله عنه كربة من كرب يوم القيامة، ومن يسر على معسر، يسر الله عليه في الدنيا والآخرة.§[Wer einem Gläubigen eine Sorge des Diesseits nimmt, dem nimmt Allah eine der Sorgen am Tage der Auferstehung. Und wer einem Notleidenden seine Erschwernis erleichtert, dem wird Allah Erleichterung im Diesseits und im Jenseits zuteilwerden lassen]", "فاتقوا الله عباد الله"])
        XCTAssertEqual(hadiths("قال النبي صلى الله عليه وسلم ما نقصت صدقة من مال. فأنفقوا يا عباد الله"),
                       ["قال النبي صلى الله عليه وسلم", "§5512§ما نقصت صدقة من مال.§[Wohlstand wird nicht durch Spenden verringert]", "فأنفقوا يا عباد الله"])
        XCTAssertEqual(hadiths("لا تتبعن سنن من كان قبلكم شبرا بشبر وذراعا بذراع"),
                       ["§3355§لا تتبعن سنن من كان قبلكم شبرا بشبر وذراعا بذراع§[Ihr werdet gewiss den Sitten derer folgen, die vor euch waren, Schritt für Schritt und Elle für Elle]"])
        XCTAssertEqual(hadiths("لا يؤمن أحدكم حتى يحب لأخيه ما يحب لنفسه"),
                       ["§4717§لا يؤمن أحدكم حتى يحب لأخيه ما يحب لنفسه§"])
        XCTAssertEqual(hadiths("المؤمن القوي خير وأحب إلى الله من المؤمن الضعيف"),
                       ["§5493§المؤمن القوي خير وأحب إلى الله من المؤمن الضعيف§[Der starke Gläubige ist besser und lieber bei Allah, als der schwache Gläubige]"])
    }

    func testWhatManyHadithsShareIsNoHadith() {
        for text in ["اللهم إني أعوذ بك من شر ما عملت", "أشهد أن لا إله إلا الله وأشهد أن محمدا عبده ورسوله", "اتقوا الله عباد الله وصلوا أرحامكم وأحسنوا إلى جيرانكم", "قال رسول الله صلى الله عليه وسلم", "قل هو الله أحد الله الصمد لم يلد ولم يولد ولم يكن له كفوا أحد"] {
            XCTAssertEqual(hadiths(text), [text])
        }
    }

    /// Praying is not fasting: a hadith without a German text here must not appear as its neighbour.
    func testTheNeighbourOfAHadithIsNotShown() {
        XCTAssertEqual(hadiths("قال رسول الله صلى الله عليه وسلم من صام رمضان إيمانا واحتسابا غفر له ما تقدم من ذنبه"), ["قال رسول الله صلى الله عليه وسلم", "§4196§من صام رمضان إيمانا واحتسابا غفر له ما تقدم من ذنبه§"])
        XCTAssertEqual(hadiths("قال رسول الله صلى الله عليه وسلم من قام ليلة القدر إيمانا واحتسابا غفر له ما تقدم من ذنبه"), ["قال رسول الله صلى الله عليه وسلم", "§4202§من قام ليلة القدر إيمانا واحتسابا غفر له ما تقدم من ذنبه§"])
        for text in ["قال رسول الله صلى الله عليه وسلم من قام رمضان إيمانا واحتسابا غفر له ما تقدم من ذنبه", "من قامها إيمانا واحتسابا غفر له ما تقدم من ذنبه", "قام رمضان إيمانا واحتسابا غفر له ما تقدم من ذنبه", "قال رسول الله صلى الله عليه وسلم يصبح على كل سلامى من أحدكم صدقة فكل تسبيحة صدقة وكل تحميدة صدقة وكل تهليلة صدقة وكل تكبيرة صدقة وأمر بالمعروف صدقة ونهي عن المنكر صدقة"] {
            XCTAssertEqual(hadiths(text), [text])
        }
        // The words before tell which one it is.
        XCTAssertEqual(hadiths("ولو يعلمون ما في العتمة والصبح لأتوهما ولو حبوا", before: "قال رسول الله صلى الله عليه وسلم لو يعلم الناس ما في النداء والصف الأول ثم لم يجدوا إلا أن يستهموا عليه لاستهموا ولو يعلمون ما في التهجير لاستبقوا إليه"), ["ولو يعلمون ما في العتمة والصبح لأتوهما ولو حبوا"])
    }

    func testAFewWordsOfTheImamAreNoHadith() {
        for text in ["خير أمة أخرجت للناس تأمر بالمعروف وتنهى عن المنكر", "اللهم استرنا بسترك في الدنيا والآخرة", "ونتذكر أن كل معروف صدقة", "إن الحمد لله نحمده ونستعينه ونستغفره ونعوذ بالله من شرور أنفسنا"] {
            XCTAssertEqual(hadiths(text), [text])
        }
    }

    /// These stand without quotation marks in the collection and were never found.
    func testWhatIsToldAboutTheProphetIsFound() {
        XCTAssertEqual(hadiths("كان رسول الله صلى الله عليه وسلم أجود الناس وكان أجود ما يكون في رمضان"), ["§6179§كان رسول الله صلى الله عليه وسلم أجود الناس وكان أجود ما يكون في رمضان§[Der Gesandte Allahs - Allahs Segen und Frieden auf ihm - war der großzügigste aller Menschen, und am großzügigsten war er im Ramadan, wenn er Jibril traf]"])
        XCTAssertEqual(hadiths("قال رسول الله صلى الله عليه وسلم كل معروف صدقة فلا تحقروا منه شيئا"), ["قال رسول الله صلى الله عليه وسلم", "§5346§كل معروف صدقة§", "فلا تحقروا منه شيئا"])
    }

    /// As in the app: the verses go first. What a hadith has in common with the Quran is no hadith.
    func testVersesAreNotTakenForHadiths() {
        for text in ["قال تعالى ومن يكفر بالله وملائكته وكتبه ورسله واليوم الآخر فقد ضل ضلالا بعيدا",
                     "الحمد لله الواحد الأحد الصمد الذي لم يلد ولم يولد ولم يكن له كفوا أحد"] {
            var verses = VerseCutter(quran: .shared)
            for case .text(let rest) in verses.parts(text) { XCTAssertEqual(hadiths(rest), [rest]) }
        }
    }

    /// Too much like many others: better not at all.
    func testWhatHasTooManyNeighboursIsNotShown() {
        for text in ["كان النبي صلى الله عليه وسلم يقرأ في صلاة المغرب قل يا أيها الكافرون وقل هو الله أحد",
                     "أربعا قبل الظهر وركعتين بعدها وركعتين بعد المغرب وركعتين بعد العشاء وركعتين قبل صلاة الصبح"] {
            XCTAssertEqual(hadiths(text), [text])
        }
    }
}
