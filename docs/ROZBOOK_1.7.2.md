# Rozbook 1.7.2 (build 21)

15 December 2026. Not uploaded yet. Build 20 (1.7.1) was never released; build 21 replaces it.

## What changed

- **Online speech only.** The offline switch is gone. Voice entry always uses the phone's Google speech service (`'offline': false`), which handles Urdu on most phones; offline Urdu is rarely installed. If speech is missing or there is no internet, the dialog says so and the person types instead.
- **Speak again adds.** Each turn is added on a new line instead of replacing the text. A different reading of the last turn replaces only that turn.
- **Unclear parts are listed, not fatal.** `parseVoiceAll` (voice_parser.dart) keeps every clause it can read and returns the others in `unclear`; the dialog shows them so the person can fix the text. `parseVoice` keeps its old all-or-nothing contract for the tests.
- **One review list.** `voice_review_screen.dart`: every entry as a card (direction, amount, house or person, type, date). Tap to change it in a sheet, X to remove, Speak more to add, Save all to write them in order. Money given to or got from someone still needs the person picked; the card is red until then and Save all stays off. Leaving with unsaved entries asks first.
- **Speak with AI removed from the app.** The Whisper route on the VPS was weak for Urdu. The server route still exists but the app no longer calls it, so no audio reaches Rozbook. Item hints (text only, Qwen) remain for unclear parts.
- The dialog no longer closes on a tap outside it.

## Added after tester feedback (same build)

- **Speech is English only.** Google's Urdu speech misheard too much (the emulator turned a sentence into a wrong name and Rs 5,000). The language switch is gone; the dialog asks for English speech and says to type Urdu in Roman Urdu. Typed Urdu script still parses (checked 20 common phrases), but Roman Urdu is what we tell people.
- **Udhaar is recorded, not refused.** "Ali ko 500 udhaar diye", "Ali se 500 udhaar liye", "lent 500 to Ali", "borrowed 500 from Ali" and the Urdu script forms are person entries; the person is still picked by hand. Udhaar with no gave or took word, and anything in the future ("dunga", "will", "tomorrow"), stays in the not understood list.
- **Udhaar on the family home.** Under Money out / Money in: "Money with people (udhaar)" with "I gave money to someone" and "I took money from someone". They open the Add screen with `person=1`: no House chip, "Pick the person" in red, Save off until a person is picked.
- **You will get / You will give** on the month card is tappable and scrolls to People.
- **Empty People** shows a card: "Someone owes you, or you owe someone? Add them here" with an Add a person button.
- **Walk me through.** A 5 step tour (month card, Money out/in, udhaar buttons, microphone, This month) shows once on the first family home (`home_tour_done` in shared preferences) and again from Settings, Display, Walk me through (opens `/space/<id>?tour=1`). Code in `lib/features/ledger/home_tour.dart`.

- **Speak until Stop.** `listen` takes `hold: true`: VoiceInput.kt restarts Google speech after each pause (no speech, no match, busy) and joins every stretch; the `stop` call ends it and returns one joined text. Up to 20 stretches or 3 minutes.
- **Long sentences without commas.** "okay so I have given 5000 to awais in my monthly budget I spend 500 rupees on milk" is split where "I", "then", "phir", "okay" start a new clause with its own amount, filler words are dropped, and a transfer's person is the words after "to"/"from" or before "ko"/"se".
- **Mark all read** on the alerts screen.

## Business side (same build)

- **Voice on the business Ledger tab.** The microphone in the Ledger app bar opens the same voice box and one review list (`startBusinessVoice`, `VoiceReviewScreen(business: true)`). There is no house budget in a business, so every card needs a person or customer (customers are offered); "500 petrol" shows "Pick the person or remove it". A business expenses book is a later change.
- **Speak a job.** New job has "Speak the job, 6 short questions": customer, work, when, who goes, address, price (`job_voice_screen.dart`, parsing in `job_voice.dart`). Each answer is spoken until Stop or typed. The app shows what it understood for the date, team and price, then fills the form; nothing is saved until Save. Kal means tomorrow here. The job type is guessed from camera or solar words. Team members whose name was said are ticked. The customer is never picked: matching customers are shown to tap.
- **Business tour.** 6 steps for owners and managers (New job and the 5 tabs), 2 for team members, once per phone (`business_tour_done`), replayed from Settings.

## Checked

- `flutter analyze --fatal-infos` clean, `flutter test` 246 pass.
- Emulator on dev: the tour shows once with 5 steps; I took money from someone needs a person, 300 from Bilal Bhai lowered You will get from 7,500 to 7,200; tapping the totals scrolls to People; the voice box shows English only with the Roman Urdu hint.
- Emulator against dev, typed input: "500 doodh aur chai, Bilal ko 1000 diye, kal 300 sabzi" gave milk 500, a person card for 1,000 and sabzi 300 yesterday, with "chai" listed as not understood. Picked Bilal Bhai, Speak more added "200 chai", Save all wrote three kharcha rows and one gave entry on dev. Leaving with unsaved cards asks first.
- Not checked: real speech (the emulator has no working Google speech), Urdu script spoken, Pashto.

## Before release

- Real phone: speak Urdu and English, two or three turns, Save all.
- Upload the new `docs/web/privacy.html` (no server audio any more).
- Play Data safety: a draft adding "Voice or sound recordings" (collected, ephemeral, optional, app functionality) is saved, not submitted. Audio now goes only to the phone's Google speech service; decide whether to keep that declaration before submitting.
