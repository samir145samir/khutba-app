# Khutba Live

Native iOS app (SwiftUI) that translates Arabic Friday khutbahs live into English, sentence by sentence. Quran verses are recognized on the phone and shown with their verified translation.

## How it works

1. **Phone:** records the microphone, detects speech pauses and sends 10–22 s chunks (silence is never sent).
2. **Server** (`backend/`, Cloudflare Worker): Arabic speech recognition (Whisper Large v3 Turbo on Groq), then translation by a language model into complete sentences. API keys live only here.
3. **Phone:** checks every sentence against the Quran database stored on the phone (`Packages/KhutbaCore`). If it finds a verse, it shows the Arabic text, the Saheeh International translation and the surah and ayah.

Rough running costs: about 3 cents per khutbah. Without a server address the app runs in demo mode.

## Building without a Mac

Every push to `main` runs `.github/workflows/ios.yml` on a macOS runner from GitHub:

- core tests (Quran matching, sentence handling, audio chunks)
- simulator build plus screenshots (light and dark)
- unsigned `.ipa` for installing with Sideloadly

The results end up on the `ci-output` branch and as Actions artifacts.

## Server

```
cd backend
npm install
npx wrangler secret put APP_TOKEN
npx wrangler secret put STT_API_KEY        # Groq
npx wrangler secret put TRANSLATE_API_KEY  # Groq (or another OpenAI-compatible API)
npx wrangler deploy
```

## Sources

The Arabic Quran text (Uthmani) and the English translation (Saheeh International) come from [QuranEnc](https://quranenc.com), packaged by [quran-json](https://github.com/risan/quran-json) (CC BY 4.0). The other verified Quran translations come from [QuranEnc](https://quranenc.com), unchanged: German (Frank Bubenheim), Turkish, Persian, Pashto, Dutch and Bengali (Rowwad Translation Center), Urdu (Muhammad Junagarhi), Bosnian (Muhammad Mahanovic), Albanian (Hassan Nahi), Somali (Abdullah Hasan Yaqoub), Indonesian (Ministry of Religious Affairs), French and Spanish (Noor International Center), Swahili (Ali Mohsin Al-Barwani), Hausa (Abu Bakr Jumi), Kurdish (Muhammad Salih Bamoki), Chinese (Muhammad Makeen). Russian: Elmir Kuliev (via Tanzil / quran-json).
