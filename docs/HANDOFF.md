# Handoff: state of Duebook on 10 November 2026

> **31 December 2026:** voice entry and the AI service are removed from the app and the VPS. Build 22 (1.7.3) replaces build 21 (1.7.2), which is live on closed testing. Read `codex.md`, `docs/ROZBOOK_1.7.3.md` and `docs/ROZBOOK_1.7.2.md` first. Build 20 was skipped.

This document lets a new Claude Code session, or a person, continue without the original conversation. Everything here was true when written. Secrets are named, never written out.

## 1. What exists

| Piece | Where | State |
|---|---|---|
| Flutter app, phases 0 to 4 | `app/` | Built, analyzer clean, 59 tests pass. Ledger, groups, jobs with alerts, invoicing with PDF, payments, business details, Bills tab, items report. |
| Database | `supabase/migrations/` (9 files) | Applied to dev and prod. SQL tests in `supabase/tests/` (6 files) all pass. |
| Edge Functions | `supabase/functions/` | `run_due_notifications` (push via FCM HTTP v1, in app inbox, health GET) and `backup_to_s3` (nightly dump to the owner's bucket). Deployed on dev and prod with JWT verification off; the `x-cron-secret` header is the gate. |
| Cron | pg_cron on both projects | Alerts every minute on both. Backup at 22:00 UTC on prod only. Vault holds `notify_url`, `backup_url`, `cron_secret`. |
| Public pages | `docs/web/` | Live at https://duebook.sparkingasia.com and `/privacy.html` on the owner's Hostinger account (folder `public_html/duebook` of sparkingasia.com). Uploaded by hand. |
| CI | `.github/workflows/ci.yml` | SQL tests on Postgres 16 and Flutter analyze, format, test, debug APK. Artifacts only on `main` now. |
| Release and deploy workflows | `release.yml`, `supabase-deploy.yml`, `check-secrets.yml` | Written and reading repository secrets, but none of the 12 secrets exist yet, so they have never run successfully. |
| APKs | gitignored at repo root in the cloud session only | `duebook-preview.apk` (sample data), `duebook-dev.apk`, `duebook-prod.apk` (push enabled). Rebuild locally with the commands below. |

Branch: everything is on `claude/khatabook-field-service-plan-7dg24c`. There is no `main` yet. When you create `main`, point the Hostinger upload note and the CI artifact condition at it.

## 2. Environments and public identifiers

| Thing | Value |
|---|---|
| Supabase dev project | `khatabook-dev`, ref `jepcsftdjejjzhfjnavy`, URL `https://jepcsftdjejjzhfjnavy.supabase.co`, region ap-south-1 |
| Supabase dev publishable key | `sb_publishable_oTLjMBC0q95QkO2UrJEaSg_-IkMyi0C` |
| Supabase prod project | `khatabook-prod`, ref `ohrnkvzemgfrxcuknamh`, URL `https://ohrnkvzemgfrxcuknamh.supabase.co`, region ap-south-1 (Mumbai) |
| Supabase prod publishable key | `sb_publishable_LQIHmZXNQ84ck5X3fKb6iw_HKjDceT3` |
| Firebase project | `duebook-1acb5`, Android app package `com.sparkingasia.duebook` |
| Google Cloud project for sign in | the same `duebook-1acb5` (shown as "Duebook" in the picker) |
| Web address | `duebook.sparkingasia.com` (DNS and hosting on Hostinger, under the sparkingasia.com website) |
| S3 backups | bucket `duebook-backups`, prefix `duebook/ohrnkvzemgfrxcuknamh/` |
| Deep links | `com.sparkingasia.duebook://login-callback` (auth), `https://duebook.sparkingasia.com/join/<code>` (invites, app link verification not yet published) |

### Secrets, by name and place (values are never in the repo or in chat)
- Supabase Edge Function secrets, both projects: `CRON_SECRET`, `FCM_SERVICE_ACCOUNT` (the Firebase service account JSON, key id starts `b2777b`), `BACKUP_S3_ACCESS_KEY`, `BACKUP_S3_SECRET_KEY`. Prod also has `BACKUP_S3_BUCKET`, `BACKUP_S3_REGION`.
- Supabase Vault, both projects: `notify_url`, `backup_url`, `cron_secret`.
- GitHub repository secrets (all MISSING as of now): `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`, `GOOGLE_SERVICES_JSON`, `SUPABASE_URL_PROD`, `SUPABASE_ANON_KEY_PROD`, `SUPABASE_ACCESS_TOKEN`, `SUPABASE_PROJECT_REF_DEV`, `SUPABASE_PROJECT_REF_PROD`, `SUPABASE_DB_PASSWORD_DEV`, `SUPABASE_DB_PASSWORD_PROD`. The "Check secrets" workflow (manual run) prints set or MISSING for each.
- Google OAuth client "Duebook Supabase" (Web application) with both Supabase callback URLs; its Client ID and secret are pasted into Authentication, Providers, Google on both projects. Branding (9 December): app name Rozbook, home page and privacy links, authorised domains sparkingasia.com and both full supabase.co project hosts; Publish app pressed. Android OAuth client "Rozbook Android (Play)" (package com.sparkingasia.duebook, Play SHA-1 36:00:67:...:AE:1F) added so the native picker works on Play installs. Branding is verified (logo, name Rozbook): the web account chooser says "to continue to Rozbook". Ownership of https://duebook.sparkingasia.com/ is proven in Search Console under jawadislam92@gmail.com, which has Editor (Legacy) on the Cloud project so Google links the two; keep both, or the branding check fails again.
- A Supabase personal access token named `claude-duebook` was created by the owner for the cloud session and saved as a network secret on the owner's Claude cloud "Default" environment. The owner can revoke it at supabase.com/dashboard/account/tokens. A local session does not need it; use `supabase login`.
- A Firebase service account key with id starting `f7f90b` passed through chat on 9 November and must be deleted in Google Cloud (IAM, Service accounts, firebase-adminsdk, Keys). Not yet confirmed deleted.

### Supabase Auth settings (set on both projects through the management API)
- Site URL: `https://duebook.sparkingasia.com`
- Redirect allow list: `com.sparkingasia.duebook://login-callback`, `https://duebook.sparkingasia.com/**`
- Email and password on, confirm email on, Google on. Custom SMTP on both projects (9 December): Gmail rozbook.app@gmail.com, sender name Rozbook, smtp.gmail.com:465, app password made on that account (never in the repo); email rate limit 100 an hour on prod. Templates in `supabase/templates/` (English and Urdu, logo from the website) are pasted into Authentication > Emails > Templates on prod with the subjects in `supabase/config.toml`.

### Test data
- Prod: the owner's account (Google), spaces "Personal" and "Junn" (a group with business enabled), one customer each, two entries, one job. Wipe before real launch if wanted.
- Dev: the owner's email account, plus a QA account `duebook-qa-1@sparkingasia.com` created directly in `auth.users` for automated walk throughs, with space "QA Biz", one customer and one job. Set a new password for it from the Supabase dashboard (Authentication, Users) before using it locally; the old one lived only in the cloud session.

## 3. Pending work, in priority order

### Fixes found on 9 and 10 November, not yet done

> **Status on 10 November, end of the local session: items 1, 2 and 3 are done and checked automatically.** `flutter analyze --fatal-infos` clean, `flutter test` 89 tests pass, the SQL suite passes, `tool_live_check.js` and the new `tool_offline_check.js` pass against dev. Not done: a run on a phone, the client_errors migration on prod, a commit. What checks what:
> - `test/load_errors_test.dart` opens 17 screens with the network down (fake repositories in `test/helpers/flaky_repos.dart`), checks the error and Try again show instead of a spinner, then brings the network back and checks Try again loads the data.
> - `test/no_answer_test.dart` copies a server that never answers, with the app's real background retries: the error must show at 30 seconds and stay while the retries keep hanging.
> - `tool_offline_check.js` does the same on the real web build against dev with Playwright: signs in as the QA user, blocks the job requests (fail at once, then never answer), and prints PASS or FAIL per check. Run it like `tool_live_check.js`. The QA login lives in `app/.env.qa` (git ignored, `QA_EMAIL` and `QA_PASSWORD`); load it with `set -a; . ./.env.qa; set +a`.
> - Two real bugs this found and fixed: (a) postgrest repeats a failed read three more times with 1, 2, 4 second gaps, and `SupabaseClient.from()` ignores `PostgrestClientOptions(retryEnabled: false)` (a library bug in supabase 2.16.5), so one silent server meant two minutes of spinner. `TimeoutClient` now throws `RequestTimedOut`, a subclass of http's `RequestAbortedException`, which postgrest does not repeat. `test/timeout_client_test.dart` checks a real `SupabaseClient` makes one try, not four. (b) Riverpod does not call `ProviderObserver.providerDidFail` while it is still retrying a load in the background (up to ten tries), so almost no failure was reported. `ErrorReporter.retryAndReport` is now the `ProviderScope` retry rule: Riverpod's own rule plus a report of the first failure. Reports now arrive in dev `client_errors` with the screen path of the screen on top.
> - Tools on the owner's machine, none on PATH: Node 22 at `C:\src\node`, Playwright in `C:\src\pwtools` (run with `NODE_PATH=/c/src/pwtools/node_modules`), Postgres as described below.
> - Seen but not fixed: the home screen once requests `jobs?space_id=eq.` with an empty space id; harmless but worth a look.

> Items 1 and 2 were first written earlier the same day. New pieces: `lib/core/widgets/load_error.dart` (`LoadError`, `LoadErrorScaffold`, `LoadingScaffold`, `AsyncValue.failed`), `lib/core/net/timeout_client.dart` (30 second limit, passed to `Supabase.initialize`), `test/timeout_client_test.dart`. Flutter 3.47.9 is at `C:\src\flutter` on the owner's Windows machine and is not on PATH; call `C:\src\flutter\bin\flutter.bat`.

> Item 3 is written too (10 November, local session): migration `20261110000100_client_errors.sql`, SQL test `07_client_errors_test.sql`, `lib/core/errors/error_reporter.dart` wired in `main.dart` and `app.dart`, `test/error_reporter_test.dart`. Flutter checks pass (68 tests) and the whole SQL suite passes locally, the new test included. The migration is applied to dev (by hand through the Supabase connector, version row `20261110000100` added, rules checked as the QA user in a rolled back transaction). It is NOT applied to prod. Real reports from the web build have reached the dev table. Local Postgres 16.4 is unpacked at `C:\src\pgsql` with its data in `C:\src\pgdata` (no Windows service, not on PATH). From Git Bash: `export PATH=/c/src/pgsql/bin:$PATH`, `pg_ctl -D /c/src/pgdata -o "-p 5433" -w start`, `supabase/tests/run_local.sh postgresql://postgres@127.0.0.1:5433/postgres`, `pg_ctl -D /c/src/pgdata stop`. `run_local.sh` now passes the database with `-d`, because psql on Windows ignores options that come after the database. Until it is applied the app's reports fail quietly and nothing else is affected. Reports are off in debug runs and in preview mode; at most 20 per app run; the same error once per run. Nothing deletes old rows yet. To read them: `select created_at, source, screen, message from client_errors order by created_at desc limit 50;` in the SQL editor.

1. **Screens swallow errors.** Many screens use `ref.watch(provider).value ?? CircularProgressIndicator()`, so a failed or stalled request shows a spinner forever (seen on the Jobs tab and the job detail on the owner's phone). Replace with `.when(data:, loading:, error:)` showing `errorGeneric` plus a Retry that invalidates the provider. Start with `job_detail_screen.dart`, `business_home_screen.dart` tabs, `space_home_screen.dart`, `invoice_screen.dart`, `finish_job_screen.dart`, `bill_screen.dart`.
2. **No request timeouts.** supabase_flutter has none by default; a dropped Wi‑Fi connection leaves futures pending. Wrap the client with an `http.Client` that applies a 30 second timeout, or add `.timeout()` in the repositories.
3. **Client error reporting.** Add a small `client_errors` table (insert only for the signed in user, select for nobody but the service role) and a Riverpod `ProviderObserver` plus `FlutterError.onError` hook that records message, screen, app version. Lets you read phone side failures from the database instead of asking for screenshots.
4. **Preliminary audit findings (unverified, from an automated sweep that was still running when the session moved):**
   - `jobs_repository.dart` `saveItem()` sends `cost_price_paisa` on every update, so a manager editing a catalog item (who cannot see cost) erases the owner's cost price. Omit the column unless the caller may see costs.
   - `registerDevice()` upserts `devices` on `fcm_token`; when a second account signs in on the same phone the row belongs to the first user and RLS rejects the upsert, so the first account keeps receiving alerts. Fix with a SECURITY DEFINER RPC `register_device` that deletes other users' rows for that token and upserts. Also remove the row on sign out.
   - Realtime on `job_assignees` changes does not refresh the jobs list reliably; make `set_job_assignees` bump `jobs.updated_at` so the `jobs` subscription fires.
   - Viewer role sees every write button in the ledger; RLS rejects the inserts and two call sites have no error handling. Gate the UI on `myRole`.
   - `invoice_prefix` has a check constraint of 1 to 8 characters; the business details form has no `maxLength`.
   - "Leave group" is offered to the sole owner; `protect_last_owner` rejects it. Hide the button or explain.
   - `Entry.wasEdited` treats a void as an edit because `updated_at` moves on void. Exclude voided rows.
   The three lenses not finished were: views, realtime and Edge Function payloads; screens that never show an error; auth and deep links (password reset recovery flow, invite link handling, device token on sign out). Rerun those checks.
5. **Late tag timing.** Jobs show "Late" 30 minutes after their time. The owner may want 15. One constant in `job_card.dart`.

### Changes asked for on 10 November (evening), done locally, not committed
- **No Personal book.** Migration `20261111000100_family_book.sql`: new users get a shared "Family" book (kind `group`, not business) instead of a private Personal one, and old Personal books become Family books (page "My Book" renamed "Main"). Tests: `08_family_book_test.sql`, plus updated `01` and `03`. Applied to dev by hand (version row added). NOT applied to prod. The enum value `personal` stays in the type but nothing uses it.
- **New book box** asks "What is this book for?" with two tap cards, Family or Business, instead of the "This is a business" switch. Labels say "book" now (New book, Join a book, Books).
- **Switches** (all of them, through the theme): the off state has a dark knob with a cross on a white track with a border; on has a tick.
- **Contacts.** `lib/features/contacts/`: on Android and iPhone the app asks for contacts access once (own short reason first, then the phone's prompt; "Open phone settings" if refused for good). Add person has "Pick from contacts" and suggests matching contacts while a name is typed. Book menu has "Import contacts": checkboxes, Select all, people already in the book are greyed out. On the web (and as a second way on phones) it takes a `.vcf` or `.csv` contacts file. `READ_CONTACTS` in the Android manifest, `NSContactsUsageDescription` in iOS `Info.plist`. Uses `flutter_contacts` 2.6 and `file_picker` 10.3 (11.x does not compile here: with AGP 9 and `android.builtInKotlin=false` it skips its Kotlin build).
- `tool_features_check.js` checks all of the above on the web build against dev (run it like `tool_live_check.js`). `tool_offline_check.js` now opens the second job card instead of looking for a 3:00 job; `tool_live_check.js` reuses "Test Customer".
- **Local test login (web on this PC only).** `app/tool_build_local_web.sh` builds the web app with `DEV_AUTO_EMAIL`/`DEV_AUTO_PASSWORD` from `app/.env.qa`; it then signs in as the QA user by itself and skips the welcome and PIN screens. The rule (`devAutoSignInAllowed` in `app_config.dart`) only allows it on the web at localhost or 127.0.0.1; phones and normal builds ignore it (`test/dev_auto_sign_in_test.dart`). Never upload that build: it carries the QA password. Serve it with the `duebook-web` entry in `.claude/launch.json` (python http.server on 8099).
- Node for the tools: `C:/laragon/bin/nodejs/node-v22`, with `NODE_PATH=/c/src/pwtools/node_modules`.

### Google sign in and Forgot password fixes (8 December, version 1.6.2, build 18)
- **Google sign in did nothing on the Play copy.** On the emulator a copy signed with a key Google does not know gets `canceled` with "[16] Account reauth failed." from Credential Manager, and the app treated that as the person closing the picker. Play re-signs the app with its own key (SHA-1 36:00:67:24...), which Google's Android OAuth client does not know yet, even after adding it in Firebase. Now `googleCancelledByPerson` (auth_repository.dart, test `google_cancel_test.dart`) treats any cancel that carries a bracketed Google code as a refusal, and the app opens the Google page in the browser instead (`signInWithOAuth`). Checked on the emulator: upload-key copy signs in natively; debug-key copy falls back to Chrome. To get the native picker back on Play installs, add an Android OAuth client (package com.sparkingasia.duebook, SHA-1 36:00:67:24:5C:1A:0D:FD:70:A6:26:FA:AB:6E:C9:78:C3:3C:AE:1F) in Google Cloud Credentials of project 490215278559, signed in as the Google account that owns Firebase duebook-1acb5.
- **Forgot password** in the app now asks for the link with the implicit flow (a separate `GoTrueClient`) and `redirectTo` the web page `reset-password.html` (`AppConfig.passwordResetPage`, adds `?env=dev` on dev builds). Before, the PKCE link went back to the app, which has no screen to set a password. Rate limit errors show `resetTooMany` (English and Urdu). Checked on dev: /recover 200 with the page as referer.
- Play installs skip the website update banner (`installedFromPlay`).
- leoklieson92@gmail.com signed in with a password on prod at 12:36 UTC on 8 December, so the owner's old data is reachable.
- **PIN is optional.** First sign in shows "Don't use a PIN" under the Set PIN pad; Settings > Security has a "Lock with a PIN" switch (`AppSettings.pinOff`, prefs key `pin_off`). Off asks first, then clears the PIN and fingerprint. On opens Set PIN with `Navigator.push`, not go_router: the router refresh rebuilt pushed pages when lock state changed, which is why Change PIN used to start over and never close. The `/change-pin` route is gone. Set PIN scrolls on small phones. Sign out keeps a "no PIN" choice on that phone (`resetSecurity` only turns off fingerprint); a PIN that was set is still cleared, so the next sign in asks for one.
- **Delete account blank screen.** The repository signed out before the app closed the progress dialog, the router moved to the sign in page, and the dialog pop then removed that page. Now the dialog closes first, then `signOutAndForget` (settings_screen.dart) signs out and clears PIN, security settings and offline copies. Sign out and the lock screen's Forgot PIN use the same function (Forgot PIN used to clear the PIN and land on Set PIN instead of signing out). Test: `test/account_flows_test.dart`.
- **Money out with a type only.** The note can stay empty when a type is picked; the type becomes the item. The House chip has no tick overlapping its icon.
- **Who recorded what** now counts house spending too: migration `20261211000100_member_stats_kharcha.sql` (test 19). Applied to dev and prod (9 December).
- Checked on the emulator against dev: skip PIN, PIN on from Settings, Change PIN, lock after reopen, sign out, Google sign in, delete account (ends on the sign in page).
- Files: `C:/Users/jawad/Downloads/duebook-upload/rozbook-1.6.2-18.aab` (Play) and `.apk` (website, upload as duebook.apk with version.json). Build 17 was never uploaded. 9 December: build 18 sent for review on Play closed testing (Alpha, 100%), duebook.apk and version.json uploaded to Hostinger and checked (live APK is versionCode 18).
- Also in 18: Activity rows for a removed person no longer open an error page; month arrows have Previous/Next month labels; sign out keeps the "no PIN" choice.
- `app/tool_buttons_check.js` taps every button on every screen it can reach and lists errors and buttons that do nothing. Run like the live check, add `ur` at the end for Urdu. It skips buttons that delete, send, lock or sign out.

### Delete my account (8 December, version 1.6.1, build 16)
Google Play requires a way to delete the account, in the app and on the web.
- **App:** Settings > Account > Delete account. A warning, then a red "Delete my account" button, then a progress dialog. On success the app signs out and clears the PIN and the offline copies. On failure it shows the generic error and keeps the login. Code: `deleteAccount()` in `auth/auth_repository.dart`, `_deleteAccount` in `settings/settings_screen.dart`. Test: `test/delete_account_test.dart`.
- **Edge Function** `delete_account` (verify_jwt on): calls `delete_my_account()` as the person, removes the erased books' files from the `receipts` bucket, then soft deletes the auth user (`deleteUser(id, true)`) so the email is gone and sign in fails, while `created_by` columns keep a valid author.
- **Migration** `20261210000100_delete_account.sql`, test `18_delete_account_test.sql`:
  - books nobody else uses (and groups the person deleted as owner) are erased with everything in them and their audit rows
  - shared books the person owns pass to the highest role, then the longest member
  - the person leaves every book; what they wrote in shared books stays and shows as "Deleted user"
  - name, phone and photo wiped; devices, inbox, client errors, unused invites removed; links from parties cleared
  - the guards `block_delete`, `protect_last_owner` and `check_job_items` step aside only while the session flag `app.erasing_account` is on, which only this function sets
- **Applied to dev and prod** on 8 December with the version row added; the function is deployed on both. Checked live on dev with a throwaway account (200, books and files gone, sign in refused).
- **Web:** `docs/web/delete-account.html` (new, English and Urdu), `privacy.html` (deletion paragraph, contact email), `index.html` (contact email). The only contact email is jawadislam63@gmail.com. Not uploaded yet. Play Data safety needs the URL `https://duebook.sparkingasia.com/delete-account.html`.
- `kharcha_test.dart`: three tests now scroll to "Electricity bill"; from the 8th of a month the sample person entries pushed it off screen.
- Advisor note: `protect_last_owner` still has no fixed `search_path` (an old warning); fix in a later migration.

### One family book (7 December, version 1.6.0, build 15)
The family home no longer shows two systems. "I gave / I got" and the expense book are one book:
- **Home:** one card with Budget, Money in, Spent and Left, plus You will get and You will give. Below it are two buttons, Money out (red) and Money in (green), then "This month": the latest 5 house rows and person entries, mixed.
- **Add screen:** one screen (`kharcha/add_kharcha_screen.dart`), reached at `/space/:sid/add?dir=out|in&party=`. It has the Out/In switch, the amount pad, For whom (House or a person), type, note, date and invoice.
  - House rows still go to `kharcha`.
  - Person rows go to `entries`, which now have `kind` and `receipt_path`.
- **Router:** `_AddMoney` in `app_router.dart` sends business spaces to the old `AddEntryScreen`. The business side is unchanged.
- **Migration** `20261209000100_unified_book.sql`, test `17_unified_book_test.sql`:
  - type and invoice on entries, allowed on manual entries only
  - a rename of a type also renames it on entries
  - every family book gets the home list of types, and new family books get it through a trigger
- **Applied to dev and prod** on 7 December, together with `20261208000100` on prod, with both version rows added. The app version that uses them (1.6.0) is not released yet.

### Monthly kharcha book (1 December, version 1.4.0, build 9)
Asked for: the owner's younger brother gets 1 lakh a month for the house and wants each purchase, the budget left, money in, a separate record of what he bought for Bhaijaan or Awais, and a month report to share in the group. Only family groups change; business groups do not get it.
- Migration `20261201000100_kharcha.sql`, test `15_kharcha_test.sql`.
  - `budgets(space_id, month, amount_paisa)`: one row per month in which it was set; a month without a row uses the latest earlier one. Null amount means off. Written only by `set_budget` (owner or manager); read with `budget_for`.
  - `kharcha`: house spending (`direction` out) and money in (`in`), with item, type (built in code or own text), soft delete (`voided_at`). Members add, the creator or a manager edits or deletes, nobody erases. A business group is refused by the trigger and by `set_budget`.
- App: `lib/features/kharcha/`. The card sits on the family group home (`space_home_screen.dart`, hidden in business and the embedded ledger). The menu item "Monthly kharcha book" opens the budget settings for owners and managers.
  - Add kharcha / Paisa aaya with "For whom": Ghar goes in the book; a person becomes an ordinary "I gave" / "I got" entry on that person, so it shows in what they owe and never touches the budget.
  - Month screen: list, totals, spending by type, things bought for each person and what they owe now. Share as PDF or as a message.
  - Each month starts at the budget again; nothing carries over (owner's decision).
- Applied to dev and checked through the API and by tapping through the web build against dev. Applied to prod on 2 December (version row 20261201000100), then the 1.4.0 APK (build 9) was built and put in the upload folder.
- 1.4.1 (build 10): on Add kharcha and Add entry the number pad hides while the phone keyboard is up, so the item or note box stays visible. Reported from a phone on 2 December. App only, no database change. - 1.4.2 (build 11): English screens say Monthly expense book, Add expense, Money received, Home (budget), Expense report; Urdu keeps its own words.
- 1.4.3 (build 12): white titles on the red and green Add expense and Add entry bars (the theme's title colour was overriding them). Walked through on the emulator with a preview build: keyboard and pad, add for Home and for a person, month screen, PDF share.
- 1.4.4 (build 13), from field reports on 4 December:
  - Alerts while the app is open: Flutter now keeps a SnackBar that has an action on screen until closed, so the job alert never went away. `push_service.dart` now asks `MainActivity.kt` (channel `duebook/alerts`, method `show`) to post a normal Android notification; a tap comes back as method `open` (or `takeLink` on a cold start) and opens the job. The SnackBar is only a fallback, with `persist: false`. New white status bar icon `res/drawable/ic_notification.xml`, also set as the Firebase default icon in the manifest.
  - The Books screen had no bell (the callback was passed but never drawn). `features/jobs/alerts_bell.dart` shows the bell with a red count of unread alerts, on the Books screen and the business home.
  - Bill refused as "something went wrong": a job whose items all had price 0 made a Rs 0 bill, and `system_entry` failed on `entries_amount_paisa_check`. The bill screen now marks items with no price, says the bill is Rs 0 and keeps Issue off; `friendlyError` maps that constraint to the same message. Seen on prod job 9eb3ff5c (items "Cat 6 90m" and "Ios" at Rs 0). No database change.

### Delete a group (25 November, version 1.3.1, build 7)
Reported: Leave this group said "Something went wrong". Cause: the only owner cannot leave (trigger `protect_last_owner`), and the app hid the reason.
- Migration `20261126000100_delete_space.sql`, test `14_delete_space_test.sql`: `delete_space` (owner only) sets `spaces.deleted_at`, cancels waiting alerts, removes inbox rows and open invites. `is_member`, `member_role_in` and `is_job_assignee` ignore deleted spaces, so everything in it is hidden for everyone. Rows are kept; to restore: `update public.spaces set deleted_at = null where id = ...`.
- App: `delete_group_dialog.dart` asks for the PIN (the group name when no PIN is set). Leave explains the only-owner rule, and is hidden when you are alone in the group.
- Migration is on dev and prod.
- The 1.3.1 APK was built without `GOOGLE_WEB_CLIENT_ID` and `APP_VERSION` (they were missing from the build command in this file, now added), so Google sign in falls back to the browser and it shows version 0.1.0. 1.3.2 (build 8) is the same app with both and replaces it. version.json on the website shows build 8 (26 November). Phones still to update and the first real alert on a phone still to be confirmed.

### Job alerts that reach phones, and alert settings (25 November, version 1.3.0, build 6)
Reported: assigned people got no alert unless they opened the app. Cause: the family APKs 1.0 to 1.2.1 were built without `FIREBASE_ENABLED=true` and without `google-services.json`, so phones never registered (prod had one row in `devices`). **Every family APK must be built with both**, and must be checked by seeing a new `devices` row.
- App: `core/push/` registers per person, re-checks on resume, shows alerts while open, shows a card when alerts are off or registration failed, unregisters on sign out. `MainActivity.kt` makes the `duebook_jobs` channel (high importance).
- Alert settings: owner default at `/business/:sid/alerts` (`spaces.settings->job_alerts`), one job's own choice in `jobs.alert_settings`. Levels few, normal, many, custom. New job is always sent. Migration `20261125000100_alert_settings.sql`, test 13. The app needs the migration first (it calls `set_space_alerts`, `set_job_alerts`, `register_device`).
- Edge Function `run_due_notifications`: one bad phone no longer fails the rest; no unconfirmed reminder once the work has moved on. Migration and function are on dev and prod (prod function version 11). The APK and version.json still have to be uploaded to Hostinger; nothing has been tried on a real phone yet.

### Offline mode (12 November, version 1.2.0, build 4; fix in 1.2.1, build 5)

1.2.1 (13 November): when the phone already knows it is offline, `OfflineSync.read` now gives the server 2 seconds even when nothing is saved for that screen. Before, a screen never opened online (for example a person's entry list) waited forever and spun. Test: "offline, a screen with nothing saved never waits on a silent server". `tool_live_check.js` now taps only elements on screen.
- **Why:** with no internet the app sat on a spinner after the fingerprint. Every request first refreshes the hourly sign-in token, and gotrue keeps retrying that with no network. Also nothing was kept on the phone.
- **Core:** `lib/core/offline/`.
  - `local_store.dart`: one JSON file per key in the app support folder; memory on web and in tests.
  - `offline_sync.dart`: `OfflineSync`, provided by `offlineSyncProvider` and created in `main.dart`.
  - `offline_strip.dart`: the bottom strip, plus the "Changes on this phone" list with Try again and Remove.
- **Reads:** every Supabase repository read goes through `_off.read(key, fetch)`. Raw server rows are saved per key, such as `jobs:<space>|<from>|<to>`, `job:<id>`, `parties:<space>`, `balances:<space>`, `entries_party:<id>` and `my_spaces:<uid>`. With no internet, or no answer within 6 seconds when a copy exists, the saved copy is used. `OfflineNoData` means nothing is saved and there is no internet; it is not retried in a loop (see the `retry` rule in `main.dart` and `ErrorReporter.retryAndReport`).
- **Writes kept and sent later:**
  - Ledger: add or edit person, add entry, reminder and reminder done.
  - Jobs: confirm, status steps, Can't finish today, reschedule, new job, book another visit, items on a job.
  - Each kind has a sender registered in its repository constructor, and `app.dart` creates the three repositories at start so every sender is ready.
  - Ids are made on the phone, so a repeat is harmless: inserts treat `23505` as done, and `create_job` and `book_follow_up` take `p_id` (migration `20261112000300_client_ids.sql`, test `12_client_ids_test.sql`, applied to dev and prod).
  - While a change waits, overlays (`ledger_offline.dart`, `jobs_offline.dart`) lay it over the saved rows: balances, totals, lists and job status.
  - Last change wins. A server refusal is kept and shown, never silently dropped.
- **Internet only:** bills, payments, voiding, editing or cancelling an entry, invites, members, new books, catalogue edits and business profile. These show "This needs internet".
- **Sign out** clears saved data and waiting changes, and warns first if anything is unsent.
- **Checked on the emulator in airplane mode:** opens, entry added (balance updated), Start work and Can't finish today. With the internet back, everything reached dev once, in order.
- Tests: `offline_sync_test.dart`, `offline_overlay_test.dart`.

### Book another visit, alert fix, navigation bar (11 November, version 1.1.1, build 3)
- **Book another visit** on finished, billed and paid jobs (`book_follow_up`, migration `20261112000200_follow_up.sql`, test `11_follow_up_test.sql`). The installer on the job or a manager picks a date (default tomorrow 10 AM). It makes a new scheduled job with the same customer, address, notes and team, plus `follow_up_of`. The first job and its bill stay as they were. Managers get "Another visit booked".
- **Alert fix, same migration:** `schedule_job_alerts` used to cancel every unsent alert for the job, including the one written just before. So "job finished", "job moved", "job cancelled" and the new visit alert never went out. It now resets only its own four reminder kinds. Both are applied to dev and prod, and `run_due_notifications` is deployed to both (same hash).
- **Buttons under the phone's navigation bar:** Android 15 draws apps behind the system bar, and buttons at the bottom of slide-up panels sat under it. `core/widgets/clear_of_system_bars.dart` wraps the whole app in `app.dart` once, so nothing draws there. `test/system_bars_test.dart` fails without it. Checked on the emulator with three-button navigation.
- `pubspec.yaml` is now `1.1.1+3`, and `docs/web/version.json` says build 3.

### Installer journey and updates (11 November, version 1.1.0, build 2)
- Nothing blocks the journey. **Start work** and **Finish job** are offered from any active status. Finishing works with no items: **Done, owner will bill** sets finished and alerts managers. "Other charge" may have no price (shows **Price needed**). Owners and managers fill **Items to take** before the visit (`/space/:sid/job/:jid/items`, `FinishJobScreen(planning: true)`), and the installer finds them already filled in. Finished jobs show **Bill needed** on the card.
- **Can't finish today** (`report_job_problem`, migration `20261112000100_job_hold.sql`, test `10_job_hold_test.sql`): reason, note and suggested date are all optional. Status becomes `on_hold` ("Needs new date"), managers are alerted, pending reminders are cancelled. Only a reschedule (managers) or a cancel leaves `on_hold`; reschedule now also brings back `working` and `on_hold` jobs, and keeps job items. Applied to dev and prod.
- `run_due_notifications` deployed to dev and prod (same hash): text for on hold, and the customer name is now looked up through the job for status alerts.
- Catalogue CSV import and export, plus a sample file (`features/jobs/catalog_csv.dart`, shared reader and writer in `core/utils/csv.dart`). Import shows new, updated and left-out rows before saving; it matches by English name.
- Fixed: saving an item as a manager who cannot see cost prices wiped the owner's cost price; an empty cost is now left alone on update (side effect: a cost can no longer be cleared to empty, only changed).
- In-app update check (`core/update/update_check.dart`): on Android it reads `https://duebook.sparkingasia.com/version.json` and offers the APK link when `build` is higher than the app's build number. Raise `version:` in `pubspec.yaml` (now `1.1.0+2`) and `build` in `docs/web/version.json` together for every release. Uses `package_info_plus` 9.
- Not done: the Android share sheet names exported CSV files with a random name instead of `duebook-items.csv` (also true for the ledger CSV).

### Family release (11 November, local session, not committed)
- **Sign in, all free.** Any password of 6 or more (app rule and `supabase/config.toml`; the hosted projects still need the dashboard change in `docs/FAMILY_RELEASE.md`). Google one tap on Android through `google_sign_in` 7 and `signInWithIdToken`, when the build has `--dart-define=GOOGLE_WEB_CLIENT_ID=490215278559-ofujd9u7gbfke9ungek71mino614er4h.apps.googleusercontent.com` (public); without it, or on iPhone without `GOOGLE_IOS_CLIENT_ID`, it falls back to the browser page. Join from an invite with only a name: Supabase anonymous sign in (`joinWithName`), the token waits in `pendingInviteProvider` and the router opens the join screen after the PIN. Settings shows Connect Google for those logins (`linkIdentityWithIdToken`) and warns before sign out.
- **Migrations, applied to dev and prod (version rows added by hand):** `20261110000100_client_errors` (prod now too), `20261111000100_family_book` (prod: Personal became Family), `20261111000200_guest_join` (name-only logins get no Family book of their own), `20261111000300_invite_crypto`. The last one fixes invites, which never worked on either real server: Supabase keeps pgcrypto in the `extensions` schema and the invite functions only looked in `public`. `00_auth_shim.sql` now puts pgcrypto in `extensions` like Supabase, so the suite catches this.
- **Fixed:** the books list (and alerts) stayed empty right after a first sign in until the app was restarted (`test/first_sign_in_test.dart`). The Language row in Settings overflowed with large text.
- **Release key:** `C:/src/duebook-keys/duebook-release.jks`, alias `duebook`, password in `app/android/key.properties` (git ignored) and a backup copy in the same keys folder. SHA-1 `A0:3F:72:FA:0E:35:74:4B:40:BA:BB:55:E8:01:C3:16:DF:22:A5:21`, SHA-256 in `docs/web/.well-known/assetlinks.json`. Invite links now have `autoVerify=true`; `docs/web/join.html` and `.htaccess` are the fallback page for /join/<code>.
- **Still open on the owner side** (all in `docs/FAMILY_RELEASE.md`): anonymous sign ins and manual linking are OFF on both projects (checked through `/auth/v1/settings`), so name-only join shows the generic error until turned on; password length still 10 on the servers; the Android OAuth client with the SHA-1 above; publish the consent screen; upload the web files.

### Owner side items still open (see `docs/STEP_BY_STEP.md`)
- Delete the old Firebase key `f7f90b` in Google Cloud.
- Put the two links on the Google Branding page, add `sparkingasia.com` as an authorised domain, publish the consent screen. Until then only listed test users can use Google sign in.
- Android signing key (Step 7) before the first Play Store build. The GitHub secrets are only needed if releases should build on GitHub; APKs can also be built locally.
- Google Play Console account (Step 8).
- Old CI artifacts over the 500 MB allowance expire by 15 November; CI runs may fail until then, or delete them under Actions, Management, Artifacts.

### Phase 5 (from `docs/PLAN.md`)
Public invoice link for customers, logo on the bill, job photos, offline queue, security review against the checklist in `docs/TECHNICAL.md`, backup restore drill, help screens, Play Store internal testing then production, Roman Urdu if wanted, iOS if anyone needs it. Also: publish `/.well-known/assetlinks.json` on duebook.sparkingasia.com with the release signing certificate SHA-256 and set `autoVerify="true"` on the `/join/` intent filter in `AndroidManifest.xml`.

## 4. Build and test locally

### One time setup
1. Install Flutter 3.47.9 stable (the version CI pins). Android Studio with the Android SDK and command line tools, JDK 17 (bundled). Run `flutter doctor` and accept licenses with `flutter doctor --android-licenses`.
2. Clone the repository and run, inside `app/`: `flutter pub get` then `flutter gen-l10n`.
3. Download `google-services.json` from Firebase console (Project settings, Your apps, the Android app) and place it at `app/android/app/google-services.json`. It is gitignored. Needed only for builds with push.
4. For the SQL tests you need a Postgres 16 server: `docker run -d --name pg16 -e POSTGRES_PASSWORD=postgres -p 5432:5432 postgres:16`, or a local install.
5. For the web walk through: Node 18+, then in `app/`: `npm init -y && npm i playwright && npx playwright install chromium`.
6. Supabase CLI for deploys: install, `supabase login`, then `supabase link --project-ref <ref>` per project when needed.

### Checks before any APK
```
cd app
dart format --output=none --set-exit-if-changed lib test
flutter analyze --fatal-infos
flutter test
cd ..
supabase/tests/run_local.sh postgresql://postgres:postgres@localhost:5432/postgres
```

### APK builds (release mode works without a keystore; it falls back to the debug key, fine for testing)
```
cd app
# sample data, no backend
flutter build apk --release
cp build/app/outputs/flutter-apk/app-release.apk ../duebook-preview.apk

# dev backend, push on
flutter build apk --release \
  --dart-define=SUPABASE_URL=https://jepcsftdjejjzhfjnavy.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=sb_publishable_oTLjMBC0q95QkO2UrJEaSg_-IkMyi0C \
  --dart-define=GOOGLE_WEB_CLIENT_ID=490215278559-ofujd9u7gbfke9ungek71mino614er4h.apps.googleusercontent.com --dart-define=APP_VERSION=<version from pubspec> --dart-define=FIREBASE_ENABLED=true
cp build/app/outputs/flutter-apk/app-release.apk ../duebook-dev.apk

# prod backend, push on
flutter build apk --release \
  --dart-define=SUPABASE_URL=https://ohrnkvzemgfrxcuknamh.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=sb_publishable_LQIHmZXNQ84ck5X3fKb6iw_HKjDceT3 \
  --dart-define=GOOGLE_WEB_CLIENT_ID=490215278559-ofujd9u7gbfke9ungek71mino614er4h.apps.googleusercontent.com --dart-define=APP_VERSION=<version from pubspec> --dart-define=FIREBASE_ENABLED=true
cp build/app/outputs/flutter-apk/app-release.apk ../duebook-prod.apk
```
All three builds share the package name, so installing one replaces another on the phone.

### Live walk through against dev (the way the cloud session checked the app)
```
cd app
flutter build web --release \
  --dart-define=SUPABASE_URL=https://jepcsftdjejjzhfjnavy.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=sb_publishable_oTLjMBC0q95QkO2UrJEaSg_-IkMyi0C
python3 -m http.server 8099 --directory build/web &
node tool_live_check.js /tmp/live http://localhost:8099/ build/web/canvaskit <qa email> <qa password>
```
It signs in, creates or opens the "QA Biz" space, creates a job, opens it from the list, and prints every request and any 4xx body. `tool_screenshots.js` does the same against the sample data build for documentation screenshots.

### Database changes
1. Add `supabase/migrations/<yyyymmdd>000<n>_<name>.sql` and a `supabase/tests/<nn>_<name>_test.sql` following the existing pattern (`test.new_user`, `test.login`, `test.check`).
2. Run the SQL suite locally.
3. Apply to dev, then prod: `supabase link --project-ref <ref> && supabase db push`. If you apply SQL by hand instead, also insert the version into `supabase_migrations.schema_migrations`, or `db push` will complain later.
4. After DDL that adds relationships, confirm PostgREST sees them: a `GET /rest/v1/<table>?select=*,<embed>&limit=1` with the publishable key returns 401 "permission denied" (relationship found, RLS blocks anon) rather than 400 PGRST200.

### Edge Functions
`supabase functions deploy run_due_notifications` and `supabase functions deploy backup_to_s3`; `supabase/config.toml` pins `verify_jwt = false` for both. Health check: `GET` the function URL with header `x-cron-secret` set to the secret; it answers `fcm_configured`, `fcm_project`, `fcm_key_id` (prefix) and the names of configured secrets, never values. To send a test alert, insert a row into `scheduled_notifications` with `kind = 'reminder_due'`, `due_at = now()`, `recipients = array[<user id>]`, `payload = '{"title": "..."}'`; the next cron tick delivers it and sets `sent_at` or `last_error`.

## 5. Things learned the hard way
- PostgREST embeds need a foreign key inside the `public` schema. Columns that reference `auth.users` cannot be embedded as `profiles`; migration `20261109000200` added the extra keys to `profiles`. Any new "who did it" column the app wants to show needs the same.
- A new Supabase project ships the `supabase_realtime` publication empty. Tables the app listens to must be added (`entries`, `parties`, `jobs`, `job_assignees`, `invoices` are in now).
- New Supabase projects default the Site URL to `http://localhost:3000`; OAuth returns land there until the app's deep link is on the redirect allow list.
- The Preview repositories hide backend mismatches. Only the live walk through or a phone finds them.
- Private repositories on the GitHub free plan have 500 MB of artifact storage; uploading a 100 MB debug APK per push fills it in a week and GitHub then silently refuses to start one job per run.
- GitHub "environments" are not available on private free plan repositories; workflows must use repository secrets.
- `1 << 62` overflows in dart2js; use `math.max`. PDF Urdu needs Noto Naskh Arabic, not Nastaliq, because the pdf package shapes Arabic with presentation forms.
- Google requires a home page and a privacy policy on an authorised domain before an OAuth consent screen can be published.
