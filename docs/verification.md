# Verification record

Completed on 29 November 2026. All data used for development tests was synthetic.

- Flutter static analysis: no issues.
- Flutter tests: WAV transport headers/payload and a narrow-phone layout check.
- Backend regression/integration suite: purchase vs enquiry, cancellations, shared bill amounts, exact evidence matching, invalid numbers, retry idempotency, two genuine identical purchases, sample repeatability, shop isolation, provider failure, correction/exclusion, deletion, profile preservation, required capability tokens, and invalidation of in-flight or retried audio after deletion.
- Browser smoke test on the Docker-hosted app: sample loads, adding an exchange changes totals, owner correction changes the count and mentioned amount, a restock insight exposes three supporting exchanges, 320/390 px phone widths render without runtime exceptions, deletion preserves the profile, and real shop setup is isolated from sample data.
- Desktop and phone screenshots inspected. See `screenshots/`.
- Optimized Android APKs built for ARM64, ARMv7 and x86-64 using the development signing key. Native foreground service source compiles as part of the Android build.
- Docker Compose builds and opens the real browser app without .env or API keys. Browser assets are checked into `web_dist/`; its SOURCE_SHA256 records the Flutter source used for the bundle.

## Not yet verified

Approved Wispr and Gemini credentials were not available. Real vendor authentication, real multilingual speech quality, translated summaries and provider latency/cost remain unverified. A connected Android 14 phone was used to verify installation, USB backend connectivity, the fictional customer roster, interaction playlist playback, analytics summary playback and stopping audio. A header overflow at the device text size was fixed and visually checked. Notification controls, microphone interruptions, background/screen-locked recording and battery drain still require testing with live transcription access. Short-form browser/OS dictation also depends on the actual device, engine, language and network.

No field pilot or user-adoption/financial-impact results are claimed. This is a working hackathon prototype, not a production accuracy or uptime guarantee.

Browser playback tests use a speech-synthesis stub to assert spoken content and cancellation. Actual native speech playback status and stop controls were separately checked on the phone. Fictional customer fixtures have regression coverage and do not create customer identities for real interactions.
