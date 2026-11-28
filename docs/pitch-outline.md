# Pitch content for the team's final PDF

## 1. Kirana Saathi

Your shop, understood. Voice-first business signals for neighbourhood kirana owners. Scaler × Wispr Flow: Livelihoods and small business.

## 2. Problem and users

A small shop owner hears purchases, product requests, price objections and praise throughout the day. Requests for unavailable products are easy to forget. Existing bookkeeping depends on deliberate entry; it does not capture what customers wanted but could not buy. Our proposed user is a kirana owner with an Android smartphone who wants practical buying and stocking decisions without documenting every exchange.

This is a problem hypothesis, not a completed field study. The team has not yet measured prevalence or willingness to pay.

## 3. Solution and demonstration

Choose a language. Describe the business aloud. Review the profile. Start a clearly indicated listening session with customer awareness. Receive reviewable purchase, demand and feedback signals. Open each insight to read the supporting exchange and correct it.

The sample demonstrates three unavailable-curd exchanges as a reason to consider a small restock. These are illustrative records, not measured pilot results. It does not invent lost revenue, profit or inventory counts.

## 4. Dependencies and risks

Flutter shares Android/browser UI. Android's microphone foreground service handles background capture. A Python/SQLite service hosts the browser release and stores shop records. Wispr's official API requires approved access and handles transcription. Gemini performs stateless structured multilingual extraction when configured. Device dictation, conservative rules and labelled samples keep the prototype inspectable without keys.

Main risks: noisy overlapping voices, mixed-language recognition, edited transcripts losing details, interactions split across audio windows, customer comfort, phone battery, network availability and API cost. Reviewable evidence, owner correction, explicit recording controls and minimal raw-audio retention reduce some risks; they do not establish accuracy. A physical-device and real-shop pilot remains necessary.

## 5. Launch and measurement

Proposed pilot: five consenting shops, initially Hindi/English, then expand only after language-specific checks. Start with short supervised sessions, then test two-hour recording sessions and screen-locked behavior. Compare extracted events with manually annotated recordings using product/type/amount accuracy and missed-event rates. Interview owners about useful restocking decisions and customer comfort. Measure battery drain, failed uploads and processing cost per shop-hour.

A go/no-go target should be set before the pilot; no achieved results are claimed. Test whether owners can complete setup and correct an observation unaided. The team should validate willingness to pay before committing to a subscription model or pricing.
