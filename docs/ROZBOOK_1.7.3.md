# Rozbook 1.7.3 (build 22)

31 December 2026. Replaces build 21 (1.7.2), which is live on closed testing. No database change.

## Voice and AI removed

The owner decided to remove voice entry and the AI service completely.
- App: no microphone on the books screen, family home, month screen, Add screen or business Ledger; no voice review list; no Speak a job. Deleted `voice_dialog.dart`, `voice_parser.dart`, `voice_review_screen.dart`, `speech.dart`, `job_voice.dart`, `job_voice_screen.dart`, `VoiceInput.kt`, the voice tools and tests, and the voice strings. The tours no longer mention the microphone.
- Android: the RECORD_AUDIO permission and the speech service query are gone.
- Privacy page: the Voice entry section and Hostinger as a provider are removed; it now says the app does not use the microphone. Effective 31 December 2026. Play Data safety must say no audio is collected.
- VPS (2.24.11.90, books.sparkingasia.com): removed the nginx include and the `rozbook_items` rate zone (backups in /root/*.before-ai-removal), the `rozbook-ai` systemd service and its env file, the `rozbook-ai` (Ollama) and `rozbook-speech` (Whisper) containers, their images, the `rozbook_ollama` volume and /opt/rozbook-ai. `deploy/rozbook-ai/` is removed from the repository. The three /rozbook-ai routes now return 404; the site root returns 200; n8n is untouched.
- Preview data: entries made on the last day of a month now show in that month (the in-memory filter compared timestamps, the server compares dates).

## What changed

Fixes from a pass over the whole app for wrong labels, colours and routes.

### Family and personal books
- **One colour rule.** Money out or gave is red, money in or got is green, on the home, person page, entry page, Activity and the business Ledger. Balances keep their colours (you will get is green).
- **Personal book add** opens the person entry screen (`AddEntryScreen`) instead of the house expense screen. Family groups still open `AddKharchaScreen`.
- **Gave / Got on a person's page** opens "I gave money to someone" / "I got money from someone" with the person picked and no House chip (`party=` implies `person=1`).
- **"What did you buy?"** is replaced by "What was it for? (optional)" on person entries, in the Add screen and the voice review list. The business voice review no longer shows "Write what it was".
- **Month screen people rows** say You will get or You will give, not Owes now. The heading is "Money with people this month".
- "I took money from someone" is now "I got money from someone". Urdu "Who is it from?" fixed.
- **Edit entry** keeps paisa, shows a message for a bad amount, and says no connection when offline.
- Import contacts is hidden for view-only members.

### Business
- Owners and managers no longer see "Done, owner will bill" or "The owner adds it".
- Late shows only on scheduled or confirmed jobs.
- A cancelled bill: the share text starts with "Bill cancelled", the header hides Received and Balance due.
- "Fully paid" shows once. Empty business name asks for the business name.
- Paying more than the balance, or paying a cancelled bill, shows a clear message.

### Sign in, books, offline
- Empty password: "Please enter your password". Email already used: a proper message.
- Joining a business book opens the business screens. Joining offline says no connection.
- Deleting a family book names people, spending and entries.
- A waiting house expense is listed as New entry.
- Offline: an empty server answer counts as saved; each local write uses its own temp file.

## Known, not fixed
Bill lines in the customer khata are written in English by the database; the bill PDF ignores Urdu; Bill/Invoice and Book/Group naming is mixed; Activity ignores house spending; Forgot PIN skips the sign-out warnings; Change PIN is titled Set a PIN; New book with an empty name closes silently; a few Urdu plurals and hardcoded English strings.

## Checked
- After the voice removal: `flutter analyze --fatal-infos` clean, `flutter test` 220 pass (voice tests removed).
- Before it: `flutter analyze --fatal-infos` clean, `flutter test` 248 pass, SQL suite passes, `tool_live_check.js` passes against dev (it now taps Skip on the business tour).
- Emulator on dev: family home shows I got money from someone; a gave entry is red; Gave on Bilal Bhai's page opens the person screen with Bilal picked and no Home chip.
- Not checked on a phone: the personal book add route (the QA account has no personal book).
- File: `C:/Users/jawad/Downloads/duebook-upload/rozbook-1.7.3-22.aab`, SHA-256 `ecb2032a78cb902c33b1864cd82c4d7ab37d4d4e9dc0c179e0b268f007489b4a`, jarsigner verified, upload key CN=Duebook. Symbols in `app/build/symbols-22/` (private).

## Design changes from the tester audit (31 December 2026)
Built from [DESIGN_PROPOSAL_2027.md](DESIGN_PROPOSAL_2027.md), with the owner's three decisions: gave red and got green, the budget as a limit, bank accounts later.
- Month card: Left is now Budget minus Spent. Money in shows on its own line and no longer raises Left. The bar shows the percent used, amber from 75%, red from 100%.
- Family home: a separate "Udhaar, all time" card holds You will get, You will give and the two person buttons. The floating New person button is replaced by "Add a person" on the People heading.
- House add screen has no people; Money in has its own types (Salary, Gifts, Refund, Other). Person add screen shows the person's balance, says I gave money / I got money, and asks for the person only after Save.
- Saved message shows the amount. New book offers Personal, Family or Business, and says when the name is missing.
- Checks: analyze clean, 220 tests, SQL suite, live walk-through against dev. No database change.
