# Kirana Saathi

**Your shop, understood.** A voice-first business companion for small kirana owners, built for the Scaler × Wispr Flow hackathon under **Livelihoods and small business**.

Choose a language, describe your shop, review the resulting profile, and start an owner-controlled listening session. The app turns conversation clips into reviewable purchase signals, product requests, stockouts, praise and price concerns. Every observation links to the words that support it. Correcting or excluding an observation updates the dashboard immediately.

![Sample shop dashboard](screenshots/overview-desktop.png)

## Try it without keys

```bash
docker compose up --build
```

Open **http://localhost:8080**. Select a language and choose **Explore a sample shop**. The sample includes a fictional owner and five fictional customers. Open Conversations to filter by customer and play their scripted exchanges; open Insights to hear the summary using device text-to-speech. These are spoken transcripts, not recorded customer audio. [USB phone testing](docs/local-phone-test.md).

Fourteen labelled sample exchanges produce six purchase signals, three unavailable-product requests and two appreciations. Sample and real shops use separate workspaces.

No `.env` file is required. The server and demo start without API keys. Short-form device dictation can work where the browser/phone supports it; it is clearly separate from continuous Wispr transcription. Type or dictate a conversation to exercise the no-key English/Hindi rules, or configure Gemini for general multilingual extraction. The basic rules deliberately cover a small catalogue and do not pretend to be a general AI model.

To avoid a port conflict: `HOST_PORT=8090 docker compose up --build`.

## Android

The optimized ARM64 APK is `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (about 19 MB). ARMv7 and x86-64 variants are also generated. To build:

```bash
flutter pub get
flutter build apk --release --split-per-abi
```

Install on Android 7 / API 24 or newer. These release-mode APKs use the **development signing key for this hackathon**, not a Play Store release. The Flutter source is shared with the browser version; continuous Android recording uses a native Kotlin microphone foreground service.

Start the backend, open **Connection / Shop settings → Shop server**, and enter your computer's LAN IP, such as `http://192.168.1.10:8080` (phone and computer on the same Wi-Fi). Android emulator: `http://10.0.2.2:8080`. For remote use, deploy behind HTTPS. Local HTTP is enabled for the hackathon prototype.

Grant microphone permission. The owner must start listening while the app is visible. After starting, the service continues when the screen locks or another app is opened, with a persistent Stop notification. Swiping the app away stops its service. App launch, sample customer browsing, interaction playlist playback, summary playback and stopping speech were verified on a connected Android 14 phone over USB. Continuous screen-locked recording still needs verification with live Wispr access.

## Enable live voice and multilingual AI

Copy `.env.example` to `.env` and fill in your own credentials on the **server**, then restart it:

```dotenv
WISPR_API_KEY=your-approved-wispr-key
GEMINI_API_KEY=your-gemini-key
GEMINI_MODEL=gemini-3.8-flash
```

For Docker, apply changed keys with `docker compose up -d --force-recreate` (a simple container restart does not reload environment variables).

Wispr's [official developer quickstart](https://api-docs.wisprflow.ai/quickstart) requires organization approval before issuing an API key. A consumer Flow Pro subscription does not establish API access. No unofficial SDK, desktop credential extraction, or reverse-engineered endpoints are used.

- **Wispr**: official REST transcription endpoint; mono 16-bit 16 kHz WAV in 20-second windows. Shop products are supplied as dictionary context. A recording session can run through multiple requests, subject to the account's API limits.
- **Gemini**: stateless Interactions API, structured JSON extraction, `store: false`. Evidence must exactly match the transcript; unsupported quotes are rejected. This reduces unsupported extraction but does not prove the transcription itself is correct.
- **Language selection**: 17 Indian language choices; availability and quality depend on the configured provider. This is not a claim that all 17 have been verified. The interface is English with selected Hindi UI strings. The summary can be translated into the selected language with Gemini. Additional language localization and per-language testing remain work for a pilot.
- **Device dictation**: optional short foreground utterances via the phone/browser recognizer, also subject to platform/language availability and possibly the OS vendor's cloud processing. It is not background recording and is not described as Wispr transcription.

Keys are not embedded in the APK or browser bundle. Provider errors remain visible; the app never silently substitutes sample data for a failed recording.

## Local development

Flutter 3.47.2 / Dart 3.13.2 was used for this build. Python 3.12 or newer runs the backend without third-party packages.

```bash
./scripts/build_web.sh
PORT=8090 python3 server/app.py
```

Open http://localhost:8090. The Python server loads a local `.env` if present. Restart after changing credentials. `build_web.sh` refreshes `web_dist/`, the checked-in browser release used by Docker, and records a source hash in `web_dist/SOURCE_SHA256`. This avoids downloading a full Flutter toolchain when judges start the app. Rebuild the bundle after editing Flutter source.

```bash
flutter analyze
flutter test
python3 -m unittest server.test_app -v
cd qa && npm ci
APP_URL=http://localhost:8080 npm test
```

## How the data works

The backend stores shop profiles, conversation text and observations in SQLite. Docker's named `shop-data` volume persists across container restarts. A random UUID shop capability token stays on the device; API requests require it. Another token cannot read or modify that shop's observations. This is prototype capability-based isolation, not a production login/recovery system. Losing browser/device storage loses convenient access to that token.

A request for a product is not a purchase. An unavailable product is missed demand, not a known lost-sale value. A purchase signal counts an extracted product interaction, not a unique invoice. Product quantities are not combined across unknown units. Only explicitly stated product-level amounts contribute to the displayed mentioned amount; shared bill totals are not copied to each product. No metric is described as audited revenue, profit, inventory, or market share.

The dashboard summarizes **all stored conversation clips**, not a date-filtered daily ledger. A 20-second clip may span or contain multiple exchanges. Speaker identification, robust conversation segmentation, cross-window deduplication and multi-party noisy-shop accuracy are not yet validated. Owner review is essential.

## Recording and privacy

Inform people in the shop before starting. The app asks the owner to confirm, shows recording status, and exposes pause/stop controls. Audio exists transiently in memory for capture/upload and is not written to the server's filesystem. Wispr receives the audio for processing, and Gemini receives transcripts/context when configured; provider retention is governed by their terms. The app does not imply it can control provider retention.

Android buffers at most eight upload chunks in memory. Network uploads are retried with the same request ID so retries do not double-count. If retries fail or the queue fills, recording stops and an error explains that some audio was not saved. This prototype does not promise offline transcription or a durable offline audio queue. Raw audio is discarded rather than retained indefinitely. Transcripts and observations can be permanently deleted from Settings while preserving the business profile.

## Submission materials

- [Hackathon requirements and status](docs/hackathon.md)
- [Three-minute demo script](docs/demo-script.md)
- [Pitch content](docs/pitch-outline.md)
- [Current idea](idea.md) and [proposed impact](impact.md)

Source repository: [Shivyoddha/kirana-saathi](https://github.com/Shivyoddha/kirana-saathi) (public). The YouTube video, final PDF pitch deck, optional public hosting link and hackathon submission still need to be completed by the team.
