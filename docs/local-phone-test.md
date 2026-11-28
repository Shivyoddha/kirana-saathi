# Local phone test

This scenario uses **fictional people and scripted conversations**, not recorded customer audio. Playback reads the text with the phone/browser text-to-speech engine. Wispr/Gemini keys are not required for this sample scenario.

## Test shop

- Shop: Sharma General Store, Indore, Madhya Pradesh (fictional fixture).
- Owner: Suresh Sharma (fictional).
- Products: milk, atta, biscuits, Maggi, rice and curd.
- Goal: understand purchases, unmet demand and customer feedback.

## Fictional customer list

- Asha: 4 exchanges - Amul milk purchase, unavailable curd, sugar-free biscuit enquiry, service appreciation.
- Ramesh: 3 exchanges - Aashirvaad atta purchase, Amul milk purchase, sugar-free biscuit enquiry.
- Meena: 3 exchanges - fresh milk appreciation, rice price concern, Amul milk purchase.
- Karim: 2 exchanges - Parle-G purchase and unavailable curd.
- Pooja: 2 exchanges - unavailable curd and Maggi purchase.

The sample contains 14 exchanges, 6 purchase signals, 3 unavailable-product exchanges, 2 enquiries, 2 appreciations and 1 price concern. Explicitly mentioned purchase amounts total INR 570. This is synthetic sample data, not shop revenue.

## Try the interaction list and analytics

1. Open **Conversations**. Pick a customer chip to see that customer's exchanges.
2. Tap **Play interactions** to hear the visible list. **Stop audio** stops playback.
3. Open an individual exchange and tap **Play interaction**. Review its extracted observation.
4. Open **Insights** and tap **Listen to summary** for the analytics readout.
5. Change an observation to Product enquiry or exclude it. Return to Overview to see the counts and amount update.

Customer labels exist only on these predefined sample fixtures. The live analytics pipeline does not identify real customers or construct personal customer profiles.

## USB connection

With USB debugging authorized and the phone connected:

```bash
adb -d reverse tcp:8092 tcp:8092
adb -d install --user 0 -r build/app/outputs/flutter-apk/app-debug.apk
adb -d shell am start -n com.kiranasaathi.app/.MainActivity --es server http://127.0.0.1:8092 --ez demo true
```

The launch options apply only to a debuggable build. This command loads the labelled sample shop and persists the server address. The laptop's Docker app must keep running on port 8092. Unplugging USB removes this connection; use a reachable LAN/HTTPS server for wireless use.

The scripted fixture is preclassified so it is inspectable without service keys. Test live speech recognition and general AI extraction separately once approved keys are available. Device text-to-speech requires an installed voice and audible media volume; language support depends on the engine.
