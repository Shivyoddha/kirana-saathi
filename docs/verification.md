# Verification record

Completed on 29 November 2026. All data used for development tests was synthetic.

Gemini-only migration: 41 backend tests and both Flutter tests pass; the browser release compiles with Flutter 3.50.1. Focused analysis has no errors or warnings, with three existing Material import deprecation info messages from the newer SDK. Tests cover audio-to-insights with mocked responses, retry deduplication, silence, transient provider retries, persistent failures and static-asset revalidation. Browser releases use versioned loader/entrypoint URLs, and voice actions refresh the server configuration before recording. A fresh browser setup page was inspected. Docker recovered after its stale runtime socket folders were quarantined; the app is deployed on localhost:8080 with HTTP 200 and a successful health response. The configured Gemini key can list models, but synthetic transcription requests returned HTTP 503 or timed out, including checks against alternative models. Successful live transcription and the updated Android APK remain unverified. Earlier browser/phone checks below describe the preceding release.

- Flutter static analysis: no issues.
- Flutter tests: WAV transport headers/payload and a narrow-phone layout check.
- Backend regression/integration suite: purchase vs enquiry, cancellations, shared bill amounts, exact evidence matching, invalid numbers, retry idempotency, two genuine identical purchases, sample repeatability, shop isolation, provider failure, correction/exclusion, deletion, profile preservation, required capability tokens, and invalidation of in-flight or retried audio after deletion.
- Browser smoke test on the Docker-hosted app: sample loads, adding an exchange changes totals, owner correction changes the count and mentioned amount, a restock insight exposes three supporting exchanges, 320/390 px phone widths render without runtime exceptions, deletion preserves the profile, and real shop setup is isolated from sample data.
- Desktop and phone screenshots inspected. See `screenshots/`.
- Optimized Android APKs built for ARM64, ARMv7 and x86-64 using the development signing key. Native foreground service source compiles as part of the Android build.
- Docker Compose builds and opens the real browser app without .env or API keys. Browser assets are checked into `web_dist/`; its SOURCE_SHA256 records the Flutter source used for the bundle.

## Not yet verified

Gemini credentials were not available. Real vendor authentication, real multilingual speech quality, translated summaries and provider latency/cost remain unverified. A connected Android 14 phone was used to verify installation, USB backend connectivity, the fictional customer roster, interaction playlist playback, analytics summary playback and stopping audio. A header overflow at the device text size was fixed and visually checked. Notification controls, microphone interruptions, background/screen-locked recording and battery drain still require testing with live transcription access. Gemini dictation depends on microphone permission, provider availability and network access.

No field pilot or user-adoption/financial-impact results are claimed. This is a working hackathon prototype, not a production accuracy or uptime guarantee.

Browser playback tests use a speech-synthesis stub to assert spoken content and cancellation. Actual native speech playback status and stop controls were separately checked on the phone. Fictional customer fixtures have regression coverage and do not create customer identities for real interactions.


## Gemini 3.5 Flash Lite live check

On 29 November 2026, transcription and analysis were both switched to `gemini-3.5-flash-lite` in the running container and persistent configuration. A synthetic recording passed through the real `/api/audio` endpoint, produced an accurate transcript, saved one conversation, and extracted two supported observations: a milk sale with quantity 2 and amount INR 60, and a rice stockout. The observations contained exact transcript evidence. The isolated test conversation was cleared afterward. The container is healthy on localhost:8080. The earlier HTTP 503/timeouts above describe the previous model configuration.
