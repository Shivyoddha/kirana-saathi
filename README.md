# Kirana Saathi

**Your shop, understood.** A voice-first business companion for small kirana owners, powered by Gemini for transcription and multilingual business analysis.

Choose a language, describe your shop, review the resulting profile, and start an owner-controlled listening session. The app turns conversation clips into reviewable purchase signals, product requests, stockouts, praise and price concerns. Every observation links to the words that support it. Correcting or excluding an observation updates the dashboard immediately.

![Sample shop dashboard](screenshots/overview-desktop.png)

## Listen to a dated report

Open **Insights & report**. It starts with **All dates**, matching the analytics totals on the other pages. Choose **Daily**, **Weekly**, or **Monthly** to filter around the reference date, or use the date-range button for custom dates. Switching between timeline options keeps the reference date fixed. The report shows how many saved conversations are included; an empty selection offers **Show all saved analytics**. Dates are inclusive in your device timezone; weeks start on Monday. All report totals, recommendations, review items, and the timeline use only conversations in that range. Periods with no conversations are omitted from the timeline, and empty ranges explicitly show that there is no data.

Select a language from the header and choose **Listen in [language]**. Gemini translates the selected report automatically before device text-to-speech reads it aloud. **Read in [language]** displays the translation without playback; **Stop audio** ends playback. Changing dates, timeline, language, or shop stops the previous narration. Non-English reports need the Gemini key, and playback depends on voices available on your browser/device.

## Try it without keys

```bash
docker compose up --build
```

Open **http://localhost:8080**. Select a language and choose **Explore a sample shop**. The sample includes a fictional owner and five fictional customers. Open Conversations to filter by customer and play their scripted exchanges; open Insights to hear the summary using device text-to-speech. These are spoken transcripts, not recorded customer audio. After setting up your own shop, use **Demo shop** above the dashboard (or **Switch to demo shop** in Settings) to return to the demo, even when your shop has no conversations. Select **Your shop** to return to your business. Each shop keeps its own profile and conversations; sample data is created only on the first demo visit and is not reloaded when you switch back. [USB phone testing](docs/local-phone-test.md).

Fourteen labelled sample exchanges produce six purchase signals, three unavailable-product requests and two appreciations. Sample and real shops use separate workspaces.

No `.env` file is required. The server and demo start without API keys. Voice transcription requires a Gemini API key. Type a conversation to exercise the no-key English/Hindi rules, or configure Gemini for general multilingual extraction. The basic rules deliberately cover a small catalogue and do not pretend to be a general AI model.

The host port defaults to **8080**. To use another port, run `HOST_PORT=8090 docker compose up --build` and open **http://localhost:8090** instead. The container still listens internally on 8080.

## Android

The previously built ARM64 APK is `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (about 19 MB). Rebuild from the current source to include the Gemini-only voice changes; ARMv7 and x86-64 variants are generated too:

```bash
flutter pub get
flutter build apk --release --split-per-abi
```

Install on Android 7 / API 24 or newer. These release-mode APKs use the **development signing key for this hackathon**, not a Play Store release. The Flutter source is shared with the browser version; continuous Android recording uses a native Kotlin microphone foreground service.

Start the backend, open **Connection / Shop settings → Shop server**, and enter your computer's LAN IP, such as `http://192.168.1.10:8080` (phone and computer on the same Wi-Fi). Android emulator: `http://10.0.2.2:8080`. For remote use, deploy behind HTTPS. Local HTTP is enabled for the hackathon prototype.

Grant microphone permission. The owner must start listening while the app is visible. After starting, the service continues when the screen locks or another app is opened, with a persistent Stop notification. Swiping the app away stops its service. App launch, sample customer browsing, interaction playlist playback, summary playback and stopping speech were verified on a connected Android 14 phone over USB. Continuous screen-locked recording still needs verification with live Gemini access.

## Enable live voice and multilingual AI

Copy `.env.example` to `.env` and fill in your own credentials on the **server**, then restart it:

```dotenv
GEMINI_API_KEY=your-gemini-key
GEMINI_MODEL=gemini-3.5-flash-lite
GEMINI_TRANSCRIPTION_MODEL=gemini-3.5-flash-lite
```

Start or update the app with:

```bash
HOST_PORT=8080 docker compose up --build -d --force-recreate
```

In PowerShell, use `$env:HOST_PORT='8080'` followed by `docker compose up --build -d --force-recreate`. Recreating the container reloads `.env`; a simple restart does not. The named shop-data volume is preserved.

**Gemini 3.5 Flash Lite is the verified working default for both transcription and analysis.** A live synthetic recording was transcribed, saved as a conversation, and produced the expected milk purchase (quantity 2, ₹60) and rice stockout signals. Earlier tests with Gemini 3.8 Flash returned HTTP 503 or timed out. See the [verification record](docs/verification.md) for the test scope and remaining limitations.

To use voice in the browser:

1. Open **http://localhost:8080**, choose your language, and select **Your shop** if you are in the sample shop.
2. Tap the microphone and allow browser microphone access. Speak your shop story, then tap again to finish and transcribe it. Wait for the text before choosing **Understand my shop** and reviewing the profile.
3. From the dashboard, choose **Start listening** and confirm people have been informed. Audio is processed in 20-second windows; pause/stop also uploads the final partial clip. Wait for processing before checking Conversations and Insights.
4. For a short exchange, open **Add conversation → Record with Gemini**, finish dictating, review the transcript, and select **Find insights**.

Use localhost for local browser microphone access, or HTTPS for remote hosting. The browser uses the API on the same origin as the page. A **Gemini key configured** badge confirms configuration; a successful provider response is still required to transcribe audio.

- **Gemini**: handles shop setup dictation, short conversation dictation, continuous audio transcription, profile extraction, multilingual insight extraction and summary translation using `GEMINI_API_KEY`. Audio is mono 16-bit 16 kHz WAV, uploaded in 20-second windows for continuous listening. Requests use the stateless Interactions API with structured JSON and `store: false`. `GEMINI_TRANSCRIPTION_MODEL` optionally overrides the audio model; otherwise it uses `GEMINI_MODEL`. The default is `gemini-3.5-flash-lite`, which supports audio input and structured output. Evidence must exactly match the transcript; unsupported quotes are rejected. This reduces unsupported extraction but does not prove the transcription itself is correct.
- **Speech playback**: uses the device/browser text-to-speech engine to read saved transcripts and summaries.

Keys are not embedded in the APK or browser bundle. Provider errors remain visible; the app never silently substitutes sample data for a failed recording.

Temporary provider HTTP 502/503/504 errors receive up to three attempts. If processing still fails or the provider cannot be reached, the alert explains that the recording was not saved. Check the error and retry; failed raw audio is not retained for later recovery. A quota/rate-limit error or rejected API key has its own message.

## Local development

The Gemini-only browser bundle was built with Flutter 3.50.1 / Dart 3.14.0. Python 3.12 or newer runs the backend without third-party packages.

```bash
./scripts/build_web.sh
PORT=8090 python3 server/app.py
```

Open http://localhost:8090. The Python server loads a local `.env` if present. Restart after changing credentials. `build_web.sh` refreshes `web_dist/`, the checked-in browser release used by Docker, and records a source hash in `web_dist/SOURCE_SHA256`. It also versions the loader and application script URLs so a new deployment loads the updated app without clearing saved shop data. This avoids downloading a full Flutter toolchain when judges start the app. Rebuild the bundle after editing Flutter source.

```bash
flutter analyze lib test --no-fatal-infos
flutter test
python3 -m unittest server.test_app -v
cd qa && npm ci
APP_URL=http://localhost:8080 npm test
```

The current backend suite has **41 passing tests**. Both Flutter tests pass, and the browser release builds successfully. Analysis reports three Material import deprecation notices with the newer SDK. Live microphone behavior and provider accuracy still depend on the device, language, network and recording conditions.

## How the data works

The backend stores shop profiles, conversation text and observations in SQLite. Docker's named `shop-data` volume persists across container restarts. A random UUID shop capability token stays on the device; API requests require it. Another token cannot read or modify that shop's observations. This is prototype capability-based isolation, not a production login/recovery system. Losing browser/device storage loses convenient access to that token.

A request for a product is not a purchase. An unavailable product is missed demand, not a known lost-sale value. A purchase signal counts an extracted product interaction, not a unique invoice. Product quantities are not combined across unknown units. Only explicitly stated product-level amounts contribute to the displayed mentioned amount; shared bill totals are not copied to each product. No metric is described as audited revenue, profit, inventory, or market share.

The dashboard summarizes **all stored conversation clips**, not a date-filtered daily ledger. A 20-second clip may span or contain multiple exchanges. Speaker identification, robust conversation segmentation, cross-window deduplication and multi-party noisy-shop accuracy are not yet validated. Owner review is essential.

## Recording and privacy

Inform people in the shop before starting. The app asks the owner to confirm, shows recording status, and exposes pause/stop controls. Audio exists transiently in memory for capture/upload and is not written to the server's filesystem. Gemini receives audio for transcription, and Gemini receives transcripts/context for analysis when configured; provider retention is governed by their terms. The app does not imply it can control provider retention.

Android buffers at most eight upload chunks in memory. Network uploads are retried with the same request ID so retries do not double-count. If retries fail or the queue fills, recording stops and an error explains that some audio was not saved. This prototype does not promise offline transcription or a durable offline audio queue. Raw audio is discarded rather than retained indefinitely. Transcripts and observations can be permanently deleted from Settings while preserving the business profile.

## Submission materials

- [Hackathon requirements and status](docs/hackathon.md)
- [Three-minute demo script](docs/demo-script.md)
- [Pitch content](docs/pitch-outline.md)
- [Current idea](idea.md) and [proposed impact](impact.md)

Source repository: [Shivyoddha/kirana-saathi](https://github.com/Shivyoddha/kirana-saathi) (public). The YouTube video, final PDF pitch deck, optional public hosting link and hackathon submission still need to be completed by the team.
