# Whole khutbah on the iPhone: order for the Mac
Branch `claude/project-thread-n72gom`, never merge into main. Test app `app.khutbalive.ios`
only; `com.openkhutbah.app` stays untouched. Not while another test runs on this Mac.
Small compile errors may be fixed on the spot; push the fix to this branch with `[skip ci]`.

## 1. Files (network only, may run before)
```
mkdir -p ~/khutbah-lokal && cd ~/khutbah-lokal
curl -fL --retry 5 -C - -o Hy-MT3-7B.i1-IQ4_XS.gguf https://huggingface.co/mradermacher/Hy-MT3-7B-i1-GGUF/resolve/9426810141f5ab1052a4e623bb12f4f30879c83d/Hy-MT3-7B.i1-IQ4_XS.gguf
echo "217302865cf1af3aef334c039802a1a38e6e3311fb81d12c22797d2da6485912  Hy-MT3-7B.i1-IQ4_XS.gguf" | shasum -a 256 -c -
mkdir -p speech; B=https://huggingface.co/ggml-org/cohere-transcribe-2.0-nano-GGUF/resolve/b136349f147af4160b079e667e00601eda37a4a8
for F in cohere-transcribe-2.0-nano-Q8_0.gguf mmproj-cohere-transcribe-2.0-nano-Q8_0.gguf; do curl -fL --retry 5 -o speech/$F $B/$F; done
shasum -a 256 speech/*    # f74c2d3a…c711b7 and 8d63b09a…1ef90c, see SpeechPackage in App/Sources/LocalSpeech.swift
S=https://cdn.islamic.network/sermons/uae-awqaf/mp3
i=0; for U in 2024-09-27-ar-Our_Prophet_Muhammad_and_Peace 2024-10-18-ar-The_Honest_Employee 2024-10-25-ar-The_Muslim_Leaves_What_Does_Not_Concern_Him; do i=$((i+1)); curl -fL -o $i.mp3 $S/$U.mp3; afconvert -f WAVE -d LEI16@16000 -c 1 $i.mp3 $i.wav; done
python3 -c "
import wave
o=wave.open('bench.wav','wb'); o.setparams((1,2,16000,0,'NONE','')); [o.writeframes(wave.open(f'{i}.wav').readframes(10**9)) for i in (1,2,3)]; print(o.getnframes()/16000,'s')"    # about 1930 s
```
The sermons belong to others: only on this Mac and this iPhone, delete afterwards.

## 2. Build and install
```
swift test --package-path Packages/KhutbaCore
xcodegen generate
xcodebuild -project KhutbaLive.xcodeproj -scheme KhutbaLive -configuration Release -destination "id=$PHONE" -allowProvisioningUpdates DEVELOPMENT_TEAM=$TEAM build
```
Install with `xcrun devicectl device install app`, as for the last measurements. Then copy (data stays when the app is installed again):
```
C="xcrun devicectl device copy to --device $PHONE --domain-type appDataContainer --domain-identifier app.khutbalive.ios"
$C --source ~/khutbah-lokal/Hy-MT3-7B.i1-IQ4_XS.gguf --destination Documents/Hy-MT3-7B.i1-IQ4_XS.gguf
$C --source ~/khutbah-lokal/bench.wav --destination Documents/bench.wav
$C --source ~/khutbah-lokal/speech --destination "Library/Application Support/speech"    # not needed when the files are there already
```

## 3. Measure (about 36 minutes, screen on, app in front, nobody touches the phone)
```
xcrun devicectl device process launch --console --terminate-existing --device $PHONE app.khutbalive.ios -localBench YES
```
Lines begin with `BENCH`, the last one with `BENCH END`. Also in `Documents/localbench.txt`.
Start with a cool phone. If the app is closed by iOS or says that a model does not load: keep
the reason (`JetsamEvent` in the crash logs), then build once more with more memory, which is
allowed for this test app only, and measure again:
```
xcodegen generate --spec project-memory.yml
```
If it does work without, leave it out.

## 4. As in the mosque
Cable off, flight mode on, tap the icon "Khutbah lokal", "Khutbah starten", allow the microphone,
play a few minutes of `bench.wav` from the Mac's speaker, "Beenden", open the share sheet.
Also check until when the provisioning profile is valid (at least 2 Jan 2027).

## 5. Report
All `BENCH` lines (they hold no sermon text besides one test sentence), with or without more
memory, and the commit that was measured. Copy `Documents/localbench.txt` and
`Documents/Khutbahs/` from the phone to `~/khutbah-lokal/ergebnis/`; the texts stay off GitHub.

# Second round: the same app in the look of Open Khutbah
Only the screen is new (`App/Sources/LocalScreens.swift`); listening, translating and saving are
those of b19b9e8. Do not delete the app on the phone, or the models are gone: install over it.
Way back without the Mac: Aa button, "Einfache Ansicht". Way back with it: build b19b9e8.

1. `swift test --package-path Packages/KhutbaCore`, `xcodegen generate`, build, install as in step 2.
2. Ten minutes instead of 32: `cd ~/khutbah-lokal && cp 1.wav bench10.wav`, copy it to
   `Documents/bench.wav`, start a cool phone with `-localBench YES`. Compare with the first ten
   minutes of b19b9e8: German after about 9.4 s (minutes 0 to 4), 11.2 s (4 to 8), 13.4 s
   (8 to 12), and heat 2 not much before 370 s. Without the charger if possible.
3. Pictures of the phone: start screen, before the first text, text with a green verse box, end
   card, archive, one saved khutbah. They show sermon text: only for the owner, never GitHub.
4. Cable off, flight mode, tap the icon, "Übersetzen", speak or play two minutes, scroll back and
   to the live text again, switch to "Einfache Ansicht" and back while it runs, end, share from
   the archive.
5. Delete `Documents/bench.wav` on the phone.

# Third round: a second app, "Khutbah neu", beside the tested one
The tested app "Khutbah lokal" (899a80f, `app.khutbalive.ios`) is what the owner relies on
tomorrow. It is not built, installed, opened or changed here. The new one has its own
identifier `app.khutbalive.ios.neu`, so both stay on the phone. Never TestFlight, never main.

Two commits: the first one (60bbbb3) holds the verses, pauses and saving; the second one
only shows the German word by word. If the second does not work, build the first.

1. `swift test --package-path Packages/KhutbaCore`, then
   `xcodegen generate --spec project-neu.yml`, then build and install as in step 2 above. The
   new identifier is registered by `-allowProvisioningUpdates`. The spec writes
   `KhutbaLive.xcodeproj` anew: check `PRODUCT_BUNDLE_IDENTIFIER` in the build settings BEFORE
   installing. It has to end in `.neu`.
2. Free space first: the models need 4.7 GB once more. Copy them as in step 2 above with
   `--domain-identifier app.khutbalive.ios.neu` (Hy-MT3-7B to Documents, speech to
   Library/Application Support/speech), and `bench10.wav` to `Documents/bench.wav`.
3. Close "Khutbah lokal" on the phone (both at once do not fit in the memory). Cool phone, no
   charger, `-localBench YES` with the new identifier, about 12 minutes. Compare with 899a80f:
   German after 9.6 s (minutes 0 to 4), 10.0 s (4 to 8), 12.5 s (8 to 10), heat at most 1, 24
   texts, 9 verses, 0 failed. New in the lines: "first words after", expected 2 to 4 s.
   Two or three pictures while German is being written.
4. By hand, 5 minutes, flight mode, microphone, an Arabic sermon from a loudspeaker:
   a. the sound runs already when the round button is tapped: the first words have to be there;
   b. stop the sound for 40 seconds in the middle of a khutbah: the last sentence must turn German;
   c. lock the phone for 30 seconds while German is being written, unlock: it has to go on;
   d. scroll back and to the live text, end, open it in the archive, share.
   e. the sound: the head says "Ton wird gespeichert"; after the end the archive shares three
      files (txt, json, m4a). Play the m4a: complete, as long as the khutbah.
   f. start again, speak for a minute, swipe the app away in the middle, open it again: text
      and sound of that minute are in the archive.
   The sound is kept by `App/Sources/LocalSound.swift` (own commit after ba67f36), switch under
   the Aa button on the start screen. The bench does not record. It never leaves the phone
   unless the owner shares it, and never goes to GitHub.
   g. the archive (after the rehearsal of 31 Dec): the head of a saved khutbah says how many
      texts there are, "Ende" stands below the last one. Open the khutbah of 23:34: 10 texts.
      Play the sound with the bar below and by a tap on a time; the ring switch on silent;
      start a new khutbah right after playing: it still hears. A new recording is louder
      than the one of 23:34 (made louder when it becomes an m4a, noted in the json).
   h. while German is written, the last line is above "Khutba beenden" for a normal text.
5. Delete `Documents/bench.wav`. Which app is used tomorrow is the owner's choice.

## Vierte Runde: feste Übersetzungen (1.1.)
Nur „Khutbah neu“ (`project-neu.yml`, app.khutbalive.ios.neu). „Khutbah lokal“ und `com.openkhutbah.app` bleiben unberührt. Erst nach Samirs Ja zur Liste.
1. Kerntests laufen lassen: alle müssen grün sein, neu dabei sind `testKnownSentencesGetTheirFixedTranslation` und `testPartsOfSentencesAreLeftToTheModel`.
2. Darüber installieren, nicht löschen (Modelle und Aufnahmen liegen in der App).
3. Öffnen, im Archiv nachsehen, ob die beiden Aufnahmen vom 1.1. noch da sind und sich abspielen lassen.
4. Kleine Fehler beim Bauen auf diesem Zweig beheben, Regeln und Texte in `formulas.json` nicht ändern.

# Fifth round: a switch in the normal app (1 Jan 2027)
Replaces "Khutbah neu": from now on the translation on the iPhone is a part of Open Khutbah
(`com.openkhutbah.app`), shown only in builds with OWNTEST. `project-neu.yml` and
`project-memory.yml` are gone. Do not delete "Khutbah neu" on the phone (recordings).
Nothing of this step is uploaded.

1. `swift test --package-path Packages/KhutbaCore`. New: `testKnownHadithIsFoundAndMarked`,
   `testWhatManyHadithsShareIsNoHadith`. Their values come from the same rules in Python; if one
   differs, report both values, do not change the expected text.
2. `xcodegen generate`, then build for a device three times without signing: Debug, Release with
   `SWIFT_ACTIVE_COMPILATION_CONDITIONS=OWNTEST`, Release with `=STORE`. All three must compile.
3. Simulator: `LocalModeTests`, `LanguageMenuTests`, `NoticeTests`, `TVLinkTests`.
   Pictures `local-switch`, `local-hadith`, `local-menu` to `/mnt/project-files/lokale-kette/build46/`.
4. Small compile errors may be fixed on this branch with `[skip ci]`.

# Sixth round: everything for Build 46 together
Also holds the reading place, the pause button, the text without internet and the end by itself.
Replaces the fifth round if that one has not begun. Same steps, and in the simulator also
`LocalReadingPlaceTests`, `ReadingPlaceTests`, `EndTests`, `LockCardTests`. Nothing is uploaded.
