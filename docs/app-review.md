# Notes for App Review (paste into App Store Connect)

Open Khutbah translates the Friday sermon in a mosque. One phone listens, everyone in the mosque reads along. No account is needed.

**How to test without a mosque**
1. Continue on the first screen and allow or refuse location.
2. Settings (gear) › Help › Play a sample khutbah: it plays without microphone and server.
3. For the real function, tap Translate, agree, and play any Arabic speech next to the phone. The first text takes 15 to 30 seconds.

**Background audio:** the app keeps listening while the phone is locked, because a sermon lasts 20 to 45 minutes. It starts only by tapping Translate. iOS shows the microphone indicator, the app shows "Listening…". It stops with the red button, after 10 minutes without speech (45 before the first word), when leaving the mosque, or after 2 hours.

**Third-party AI:** before the first use the app names OpenAI (USA) and Cloudflare and asks for consent. Without consent people can still read along.

**Optional download:** Settings › Arabic khutbahs › "Your phone writes the text" is off by default. It downloads a speech recognition model (473 MB, data only, no code) from Hugging Face and then recognizes Arabic speech on the phone. The app works fully without it.

**Location:** used while the app is open to find the khutbah in the same mosque. If refused, the code on the mosque's TV works instead.

Privacy: https://openkhutbah.com/privacy · Support: https://openkhutbah.com/support
