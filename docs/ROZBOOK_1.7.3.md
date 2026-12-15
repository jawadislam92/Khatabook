# Rozbook 1.7.3 (build 22)

16 December 2026. Replaces build 21 (1.7.2), which was sent to Play review but is superseded. No database change.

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
- `flutter analyze --fatal-infos` clean, `flutter test` 248 pass, SQL suite passes, `tool_live_check.js` passes against dev (it now taps Skip on the business tour).
- Emulator on dev: family home shows I got money from someone; a gave entry is red; Gave on Bilal Bhai's page opens the person screen with Bilal picked and no Home chip.
- Not checked on a phone: the personal book add route (the QA account has no personal book).
- File: `C:/Users/jawad/Downloads/duebook-upload/rozbook-1.7.3-22.aab`, SHA-256 `3be964c5f469a89ac1e22014e5c599f9731b6a70f3b514c35cfc3bf2e4958969`, jarsigner verified, upload key CN=Duebook. Symbols in `app/build/symbols-22/` (private).
