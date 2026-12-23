# Open Khutbah

Native iOS app (SwiftUI) that translates Arabic Friday khutbahs live into English, sentence by sentence. Quran verses are recognized on the phone and shown with their verified translation.

## How it works

1. **Phone:** records the microphone, detects speech pauses and sends 10–22 s chunks (silence is never sent).
2. **Server** (`backend/`, Cloudflare Worker): Speech recognition (gpt-transcribe, with Whisper on Cloudflare as reserve and to notice hopeless sound), then translation by a language model (GPT-6 Luna) into complete sentences. API keys live only here.
3. **Phone:** checks every sentence against the Quran database stored on the phone (`Packages/KhutbaCore`). If it finds a verse, it shows the Arabic text, the Saheeh International translation and the surah and ayah.

Rough running costs: about 0.18 $ for 30 minutes in English and German. Without a server address the app runs in demo mode.

## Building without a Mac

Every push to `main` runs `.github/workflows/ios.yml` on a macOS runner from GitHub:

- core tests (Quran matching, sentence handling, audio chunks)
- simulator build plus screenshots (light and dark)
- unsigned `.ipa` for installing with Sideloadly

The results end up on the `ci-output` branch and as Actions artifacts.

## Simulated mosque (tests without a mosque)

`cd backend && npm run sim` starts the real server code on this computer and plays 300 random khutbahs with
several fake phones each: network drops, AI errors, a recording phone that dies or goes silent, late readers,
language changes, stop and restart. Speech and translation are faked, so nothing is paid and every word is known.
No recorded word may be lost, doubled or out of order, and every reader must see the same text in their language.
A failure prints its number; `npm run sim -- --only 7-123` repeats that khutbah (the timing varies a little).

It runs before every deploy: if one khutbah breaks, the old server version stays online.

## The app itself, without a mosque

Every iPhone build also runs `backend/e2e/app-test.mjs`: the app in the simulator listens to a file instead of the
microphone (`App/Sources/AppTest.swift`, not in the release) and starts, stops and saves by itself. Scenarios: normal, start
without internet, AI and internet outage, AirPods, a call (with and without the end being reported, with a backup phone), 45 minutes.
Not covered: the real microphone, a locked screen, battery and heat.

## What the app promises

- The microphone listens from the first tap; without internet it keeps up to 10 minutes and sends them later.
- A recording ends by itself after 10 minutes without speech, when the phone leaves the mosque, or after 2 hours (`AutoStop.swift`).
- Nothing is sent before the person agreed (`ConsentView`). Privacy and help pages: `backend/src/legal.ts`.
- Test settings (server address, test run) appear after five taps on the version number in Settings.

## Limits (backend/wrangler.toml)

Per day: 10 $ for everyone, 4 $ per internet address, 0.5 $ for khutbahs that were never opened at a place; 1.5 $ per khutbah.
Addresses are only counted in memory and never stored. "This is not our khutbah" in the app looks past a session (or opens an
own one); after two networks said so, later phones do too.

## Audio lab

`backend/lab` plays real khutbahs in simulated rooms (echo, murmur) through the speech and translation models and
counts wrong words and wrong meanings. Start it with the GitHub workflow "Audio lab"; runs with `api:` or a
translation model cost money and stop at the given budget. Run it before changing a model or a prompt.

## Server

```
cd backend
npm install
npx wrangler secret put APP_TOKEN
npx wrangler secret put STT_API_KEY        # Groq
npx wrangler secret put TRANSLATE_API_KEY  # Groq (or another OpenAI-compatible API)
npx wrangler deploy
```

## Website, reading page and TV

- Start pages (German, English, Turkish): `backend/site/index.template.html` with the texts in `strings.json`. `site/build.mjs`
  makes the files in `public/`; Wrangler runs it before every deploy and local start.
- Reading page and TV: `backend/public/assets/live.js`, written for TV browsers from 2018. Quran verses are found in the browser
  by `quran.js`, the same rules as in the app.
- `/tv/CODE` is the fixed address of a mosque's TV (app: Settings, "TV in the mosque"). It waits for the next khutbah there.

## Sources

The Arabic Quran text (Uthmani) and the English translation (Saheeh International) come from [QuranEnc](https://quranenc.com), packaged by [quran-json](https://github.com/risan/quran-json) (CC BY 4.0). The other verified Quran translations come from [QuranEnc](https://quranenc.com), unchanged: German (Frank Bubenheim), Turkish, Persian, Pashto, Dutch and Bengali (Rowwad Translation Center), Urdu (Muhammad Junagarhi), Bosnian (Muhammad Mahanovic), Albanian (Hassan Nahi), Somali (Abdullah Hasan Yaqoub), Indonesian (Ministry of Religious Affairs), French and Spanish (Noor International Center), Swahili (Ali Mohsin Al-Barwani), Hausa (Abu Bakr Jumi), Kurdish (Muhammad Salih Bamoki), Chinese (Muhammad Makeen). Russian: Elmir Kuliev (via Tanzil / quran-json).

## Statistics (anonymous)

- `/admin` – owner dashboard (password: GitHub secret `ADMIN_KEY`, set on deploy)
- `/stats` – public live numbers; `/m/<id>` – report for one mosque (from the app: “Mosque report”)
- What is counted: unique phones per day/week/month (device IDs hashed with salts that are deleted when the
  period ends), readers per mosque, languages, channel (app/browser/TV), hour, city and country (from the
  network, never GPS), feature use, delay, errors, cost. A phone reports only a rough come-back category
  (new / this week / last week / 2–4 weeks / longer) worked out on the phone.
- What is never stored: names, accounts, IP addresses, where a phone is, which phone was in which mosque,
  audio. Mosques with fewer than 5 readers are not shown individually. Can be turned off in the app settings.

## Own domain

Add the domain to the Cloudflare account, then uncomment `routes` in `backend/wrangler.toml` with the real
name and set `KLBackendURL` in `project.yml` to `https://<domain>`. The workers.dev address keeps working.

