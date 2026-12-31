# Notes for App Review (paste into App Store Connect)

Open Khutbah translates the Friday sermon in a mosque. One phone listens and writes the text, everyone in the mosque reads along. No account is needed.

**Days:** the service works on every day during the review. There is a daily cost limit. At other times we may open it on Fridays only, because every translation costs us money; the start screen then says so. Everything can be seen on any day with the sample khutbah.

**How to test without a mosque**
1. Continue on the first screen and allow or refuse location. The app then asks for the language of the khutbah and names the size of its speech recognition (Arabic 473 MB, Turkish 506 MB with Arabic for the verses of the Quran, data only, no code, from Hugging Face). Choose one and tap Load. Settings › Khutbah language can stop and delete each. Then it asks about notifications.
2. For a sample open Settings (gear) › Help › Play a sample khutbah. It plays without microphone and server.
3. For the real function: wait for the download (Settings › Khutbah language shows it), open the app again, tap Translate, agree, and play any speech in that language next to the phone. Turkish is the smaller download. iPhone 13 or later. Or without a download: Settings › Khutbah language › Other languages › English, tap Translate, agree, and speak. The first text takes 15 to 30 seconds.

**Background audio:** the app keeps listening while the phone is locked, because a sermon lasts 20 to 45 minutes. It starts only by tapping Translate. iOS shows the microphone indicator, the app shows "Listening…". It stops with the red button, after 10 minutes without speech (45 before the first word), when leaving the mosque, or after 90 minutes.

**Sound and third-party AI:** Arabic and Turkish speech is recognized on the phone; its sound never leaves it, only the text goes to OpenAI (USA) to be translated. For khutbahs in other languages the sound goes to OpenAI (USA) and Cloudflare. The app says which of the two applies and asks for consent before the first use; a consent for text only does not cover sound, it asks again. Without consent people can still read along.

**Location:** used while the app is open to find the khutbah in the same mosque. If refused, the code on the mosque's TV works instead.

**Notifications:** asked once after the first start, after a card that says what for. Settings › Notifications switches each off. Both are made by the phone itself, there is no push server: one when the translation on this phone stops during a khutbah (time sensitive, because the app advises Do Not Disturb while it listens), one on Fridays at 11:30.

**TV in the mosque (optional):** Settings › TV in the mosque shows an address. Opened in any browser, for example on a computer, it shows a code of six digits. Typed into the app, it connects the phone, so that only connected phones show text on that TV. It needs location; no local network or Bluetooth is used.

**Lock screen:** while this phone translates, a Live Activity shows that it is running and for how long. It holds no text of the sermon and ends with the khutbah.

**Updates:** the app asks our server whether a newer version is out and may ask to load it from TestFlight or the App Store. It never does so for the version under review, on Fridays or during a khutbah.

**Reports and misuse (guideline 1.2):** the text comes from whoever speaks into the recording phone, so
- anyone can report a khutbah: while it runs with "AA" at the top right › Report khutbah, later at the end of the saved text, in the browser below the text. The report reaches us with a notification, with the last sentences.
- after reporting, the khutbah can be hidden on the own phone.
- we can take a khutbah down for everyone at once, block the recording phone for 30 days, and stop the whole service with one switch.
- contact: https://openkhutbah.com/support

Privacy: https://openkhutbah.com/privacy · Support: https://openkhutbah.com/support
