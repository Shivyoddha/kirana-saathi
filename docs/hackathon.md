# Hackathon requirements

Checked 29 November 2026 against the [official landing page](https://hackos.scaler.com/wispr/), [public dashboard source](https://hackos.scaler.com/wispr/dashboard.html), and the participant dashboard screenshot supplied in this chat.

The dashboard permits choosing a real problem within one of five themes and explicitly permits replacing the Round 1 idea. Kirana Saathi fits **Livelihoods and small business**. The required scope is one working end-to-end voice-first prototype, rather than a complete production product.

The supplied participant screenshot shows the submission closing **30 November 2026**. The dashboard's embedded brief says 11:59 pm; verify the actual participant countdown before submission. The older landing page still says 29 November, so the participant dashboard is the more relevant source for this entry. Results are shown as 2 December, with the finale on 13 December.

## Requirements addressed by this repository

- Docker Compose opens the actual app on a published port.
- App startup and sample exploration require no secret keys or .env file.
- `.env.example` documents optional server keys with empty placeholders.
- Flutter Android client plus the same Flutter app in a browser for evaluation.
- Main flow: language, voice story, reviewed profile, listening, evidence-backed insights.
- No-key short dictation where device speech recognition is supported; Wispr Flow can also dictate into text fields.
- Conservative no-key analysis and labelled samples; real multilingual extraction requires Gemini and continuous transcription requires approved Wispr API access.
- Original application and native/background code, analytics and meaningful tests.

## Still required from the team before submitting

1. Source is published at **https://github.com/Shivyoddha/kirana-saathi**. Keep it public through the required evaluation period.
2. Record and upload a **public or unlisted YouTube demo, at most three minutes**. Use `demo-script.md` as the storyboard; do not present sample data as a real pilot.
3. Create the final **PDF pitch deck** covering problem, users, dependencies/risks and launch plan; use `pitch-outline.md` as its content.
4. Optional: host the browser prototype at a public HTTPS link and keep it reachable during evaluation. Localhost is not a public submission URL.
5. Test real voice input and screen-locked Android recording on a physical device with approved keys. Phone app launch and sample playback have been checked on a physical device; service keys are still unavailable.
6. Check the participant dashboard's current rules and then submit. This build has not submitted anything.

The dashboard encourages a few real users to finish the task unaided. No user testing, adoption, revenue impact or language accuracy has been fabricated. No numeric scoring weights were verified, and none are claimed here.

The hackathon also emphasizes using Wispr Flow while building. Work performed in this coding session does not by itself prove a participant's Flow usage; use the sponsor's tool honestly in your own preparation and demo.
