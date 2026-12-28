# Open Khutbah

Native iOS app (SwiftUI) that translates Arabic Friday khutbahs live into English, sentence by sentence. Quran verses are recognized on the phone and shown with their verified translation.

## How it works

1. **Phone:** records the microphone, cuts it at pauses into 10–22 s pieces and turns them into text itself (Cohere Transcribe 2.0 Nano through
   llama.cpp, Arabic only, one download of 473 MB from Hugging Face). Arabic sound never leaves the phone (iPhone 13 or later).
   Khutbahs in other languages go to the server as sound, after the person has agreed.
2. **Server** (`backend/`, Cloudflare Worker): takes the text (or turns the sound of other languages into text with gpt-transcribe) and lets a language model (GPT-6 Luna) translate it into complete sentences. API keys live only here.
   It works every day, or on Fridays and single days only (the owner switches this in the dashboard), 90 minutes per khutbah, up to `DAILY_BUDGET_USD` per day (`days.ts`, `directory.ts`,
   tested by `npm run limits`). It refuses Arabic sound (`SOUND_ON = "all"` in tests only); sound for other languages has its own limit, `SOUND_BUDGET_USD`.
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
- A recording ends by itself after 10 minutes without speech, when the phone leaves the mosque, or after 90 minutes (`AutoStop.swift`).
- No sound and no text is sent before the person agreed (`ConsentView`).
- Whoever only reads sends a cell of about 1 km, not the position; the phone picks the khutbah itself (`Directory.find`). Whoever
  records sends the exact place. Servers from before 25 Dec 2026 do not know cells: only then the app falls back to the position.
- The server gets no Arabic sound and keeps no sound at all. The text of a khutbah stays until nobody has spoken for 90 minutes (test runs: 7 days). OpenAI can keep
  the text sent for translation for up to 30 days.
- Privacy and help pages: `backend/src/legal.ts`.
- Test settings (server address, test run) appear after five taps on the version number in Settings.

## Limits (backend/wrangler.toml)

Per day: 5 $ for everyone, 2 $ per internet address, 0.5 $ for khutbahs that were never opened at a place; 0.75 $ per khutbah.
Addresses are only counted in memory and never stored.

## Audio lab

`backend/lab` plays real khutbahs in simulated rooms (echo, murmur) through the speech and translation models and
counts wrong words and wrong meanings. Start it with the GitHub workflow "Audio lab"; runs with `api:` or a
translation model cost money and stop at the given budget. Run it before changing a model or a prompt.

## Server

The live Worker talks to OpenAI (`STT_BASE_URL` and `TRANSLATE_BASE_URL` in `backend/wrangler.toml`, models `gpt-transcribe` and `gpt-6-luna`). The same keys work for any OpenAI-compatible API if you change those URLs and models.

```
cd backend
npm install
npx wrangler secret put APP_TOKEN
npx wrangler secret put STT_API_KEY        # OpenAI
npx wrangler secret put TRANSLATE_API_KEY  # OpenAI (or another OpenAI-compatible API)
npx wrangler deploy
```

## Self-hosting

`backend/wrangler.toml` is the owner's production config (domain `openkhutbah.com`). To run your own Worker, copy `backend/wrangler.example.toml` to `backend/wrangler.toml`, set `PUBLIC_URL` to your site, and add your domain under `routes` when you have one. The example has no `openkhutbah.com` routes and no personal Telegram chat id.

Optional settings, all with the current live defaults when unset:

- `CONTACT_EMAIL` — address on the privacy, help and imprint pages (default `info@openkhutbah.com`)
- `PUBLIC_URL` — origin used for share images (default `https://openkhutbah.com`)
- `OPERATOR` — imprint, as `name|street|town`
- `LAB_KEY_SHA256` — SHA-256 hex of the lab key. Unset, `/v1/lab/*` stays off
- `BROADCASTER_PIN` — unset, any phone may record, as today. Set, a phone must send the same value as `hostPin` on the WebSocket URL, as the header `x-host-pin`, or as `pin` on a `canHost` message

`backend/lab/results-cert.pem` is the public certificate that encrypts lab results. It is not a private key.

## Website, reading page and TV

- Start pages (German, English, Turkish): `backend/site/index.template.html` with the texts in `strings.json`. `site/build.mjs`
  makes the files in `public/`; Wrangler runs it before every deploy and local start.
- Reading page and TV: `backend/public/assets/live.js`, written for TV browsers from 2018. Quran verses are found in the browser
  by `quran.js`, the same rules as in the app.
- `/tv/CODE` is the fixed address of a mosque's TV (app: Settings, "TV in the mosque"). It waits for the next khutbah there.

## Sources

The Arabic Quran text (Uthmani) and all Quran translations come from [QuranEnc](https://quranenc.com), wording unchanged, without the translators' footnotes. The Arabic text, English and part of the others were taken from [quran-json](https://github.com/risan/quran-json) (CC BY-SA 4.0). Translator and version of each language are listed in `QuranIndex.sources` (app) and `QURAN_SOURCES` (`backend/src/web.ts`), and shown in the app under Settings › Sources and licences and on `/sources`. `scripts/quran_data.py` prepares the files.

## Statistics (off until the person agrees)

- `/admin` – owner dashboard (password: GitHub secret `ADMIN_KEY`, set on deploy). Also: stop everything, take one khutbah down (its phone is blocked for 30 days), read reports (kept 30 days).
- `/v1/care` – the same numbers and reports as JSON, only to read (header `x-care-key`, GitHub secret `CARE_KEY`).
- Telegram bot of the owner: `/heute`, `/woche`, `/kosten`, `/stand` (`src/telegram.ts`), an evening report, warnings. The server checks itself every 15 minutes; UptimeRobot looks from outside.
- Server, website and TestFlight uploads go out by themselves once the tests are green; the server never on Fridays from 11 to 15 o'clock in Berlin (it waits). Handing a build to Apple for the public beta or the App Store waits for the owner's yes (GitHub environment `production`), and so does an urgent server deploy in the Friday hours.
- `/stats` – public live numbers; `/m/<id>` – report for one mosque (from the app: “Mosque report”)
- What is counted: unique phones per day/week/month (device IDs hashed with salts that are deleted when the
  period ends), readers per mosque (a phone counts once a day, in the first mosque where it reads), languages, channel (app/browser/TV), hour, city and country (from the
  network, never GPS), feature use, delay, errors, cost. A phone reports only a rough come-back category
  (new / this week / last week / 2–4 weeks / longer) worked out on the phone.
- What the statistics never store: names, accounts, IP addresses, where a phone is, which phone was in which mosque,
  audio. (To run a khutbah the server knows the random numbers of the phones in it, until 90 minutes after the last words.)
  Mosques with fewer than 5 readers are not shown individually. The app asks once after the first khutbah; browser and TV pages are not counted.

## Own domain

Add the domain to the Cloudflare account, then set `routes` in `backend/wrangler.toml` (or start from `backend/wrangler.example.toml`) with the real
name and set `KLBackendURL` in `project.yml` to `https://<domain>`. The workers.dev address keeps working.

