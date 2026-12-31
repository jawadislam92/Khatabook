# Rozbook handoff for Claude Code and Codex

Updated 31 December 2026. **Voice entry and the AI service are removed (owner's decision, 31 December 2026).** Build 22 (1.7.3) has no microphone, no speech, no AI hints and no audio permission, and the VPS no longer runs the rozbook-ai gateway, Ollama or Whisper. Everything below about voice and the VPS AI service is history only. **Build 22 also carries label, colour and route fixes: see [docs/ROZBOOK_1.7.3.md](docs/ROZBOOK_1.7.3.md). Build 21 (1.7.2) brought online-only speech, multi-turn voice and the single review list: see [docs/ROZBOOK_1.7.2.md](docs/ROZBOOK_1.7.2.md). Build 20 was never uploaded.** This is a snapshot of the voice entry, AI service and Android release work. Start here before editing or releasing.

## Current state

- The product is **Rozbook**. The repository folder is Duebook, the Flutter package is duebook and the Android application ID is `com.sparkingasia.duebook`. Keep these identifiers for Play compatibility.
- The Flutter project is in `app/`. The working branch at handoff was `claude/khatabook-field-service-plan-7dg24c`. Changes are uncommitted. Run `git status --short` as well as `git diff`. Important new Dart, Kotlin, deployment and documentation files are untracked. Preserve existing work, including local Claude settings and edits to `docs/HANDOFF.md`.
- The last reported closed Alpha release was **1.7.0 (19)**. Check Play Console for live status. Internal testing is a separate track. Earlier testers saw an older Internal Early Access build.
- **1.7.1 (20)** is built and signed locally. It has **not been uploaded or published**. The server changes are live. Installing the new Android build is necessary to see the new buttons. Get explicit approval before submitting another release.
- The owner is testing with roughly 20–30 people and wants to avoid paid AI API usage and protect other applications on the shared Hostinger KVM 2 VPS.

## What shipped in build 19

Kharcha gained a microphone, Android speech recognition, an editable transcript and a local parser for English, Urdu and Roman Urdu. The parser handles number words, common amount scales, dates and categories. Each draft needs a separate save. Leaving discards remaining drafts. Optional Qwen hints help identify items when parsing fails. Only text was sent to Rozbook for these hints.

Google Play installations gained flexible updates with download progress and a restart action. Website APK installations retain the existing updater. A live Play update needs a newer eligible release. The older USB preview is a separate sample app with in-memory data.

## What changed in build 20

1. **Entry points.** Tap the microphone at the top of the books screen. Pick a writable family book if several qualify. The family book header also opens voice entry directly. The monthly Kharcha and money entry shortcuts remain. The new route is `/space/<id>/kharcha/add?voice=1`. This is an in-app shortcut. There is no Android home-screen widget.
2. **Speech options.** Choose Urdu or English. Offline Android recognition still requires Android 12+ and a supported installed language. If unavailable, the dialog offers Android speech, optional AI transcription for signed-in production users, or typing. Android speech may use its provider online. Android can return alternate transcripts. Roman Urdu can be typed.
3. **Speak with AI.** The Android recorder captures up to 12 seconds of mono 16 kHz PCM16 in memory. Tap Stop and send or let the timer expire. Cancel before sending to discard. Whisper returns editable text. The local parser prepares drafts. Qwen remains a separate optional text hint service.
4. **Transfers.** Common giving and receiving phrases trigger a person transaction. Previous person selection is cleared. The user must choose or create a person before Save becomes available. Save shows the selected name. This avoids automatically assigning a misheard name to another ledger. Existing transactions were not modified.

### Known failure and regression case

The owner said “I have given 2000 rupees to Awais Islam” and saw Rehman. The original transcript is unavailable, so the exact source of that substitution is unknown. Build 19 used the first Android transcript and created household drafts. In a synthetic English test, the new Whisper worker took 4.87 seconds and returned “I have given 2,000 rupees to a wise Islam.” Speech models can still mishear names.

Expected result for this phrase is Rs 2,000 outgoing, 200000 paisa, with **no selected person**. Choose Awais Islam explicitly and check the direction before saving. If a phrase is classified as a household expense, cancel or correct it. Do not assume every transfer, loan, future payment or mixed-language sentence is recognized. Avoid fuzzy automatic person selection. The parser treats kal and کل as yesterday for completed purchases.

## Source map

Paths in this table are relative to `app/`. Kotlin files live under `android/app/src/main/kotlin/com/sparkingasia/duebook/`.

| Area | Files |
| --- | --- |
| Version and Android setup | `pubspec.yaml`, `android/app/build.gradle.kts`, `android/app/src/main/AndroidManifest.xml`, `MainActivity.kt` |
| Navigation and microphones | `lib/core/router/app_router.dart`, `lib/features/spaces/spaces_screen.dart`, `lib/features/ledger/space_home_screen.dart`, `lib/features/kharcha/month_screen.dart` |
| Speech, transcript, consent and network requests | `VoiceInput.kt`, `lib/features/kharcha/voice_dialog.dart` |
| Local parsing and transaction review | `lib/features/kharcha/voice_parser.dart`, `lib/features/kharcha/add_kharcha_screen.dart` |
| Play updates | `PlayUpdates.kt`, `lib/core/update/update_check.dart` |
| Regression tests | `test/voice_parser_test.dart`, `test/kharcha_test.dart`, `test/catalog_csv_test.dart` (includes the mocked Play update flow) |
| Development tools | `tool/voice_preview.dart`, `tool/voice_helper.py`, `tool/voice_numbers.dart` |

## Live VPS service

The app uses the existing HTTPS host `books.sparkingasia.com` directly. The separate `duebook.sparkingasia.com` website is unchanged. No paid model API is required.

| POST path | Purpose |
| --- | --- |
| `/rozbook-ai/v1/items` | Text hints from Ollama running Qwen3 1.7B with thinking disabled |
| `/rozbook-ai/v1/speech/en` | English audio to multilingual faster-whisper small |
| `/rozbook-ai/v1/speech/ur` | Urdu audio to the same worker |

Nginx forwards to the loopback gateway on port 18766. The gateway validates the signed-in user's Supabase bearer token, shares one inference slot between requests and applies a three-second per-user cooldown. A busy service can return 429. Audio is limited to 384,000 bytes. The speech container uses CPU int8, one CPU and a 2 GiB memory limit. Ollama and Whisper remain private on loopback ports 11434 and 18767 respectively. The app does not upload a contact list for name matching.

Repository files are in [deploy/rozbook-ai](deploy/rozbook-ai/). The gateway and nginx include are deployed under `/opt/rozbook-ai/`. The systemd unit is `rozbook-ai`. Docker containers are `rozbook-ai` for Ollama and `rozbook-speech` for Whisper. See `gateway.py`, `route.conf`, `rozbook-ai.service`, `Dockerfile` and `speech.py`. Keep credentials, SSH keys, signing material, recordings and real user tokens out of this document and Git.

Read-only checks from an authorized VPS terminal

```sh
systemctl is-active rozbook-ai
docker stats --no-stream rozbook-ai rozbook-speech
nginx -t
for path in items speech/en speech/ur; do
  curl -sS -o /dev/null -w "%{http_code}\n" -X POST "https://books.sparkingasia.com/rozbook-ai/v1/$path"
done
```

All three unauthenticated requests returned 401 at deployment. The site root returned 200. Silence returned an empty Urdu transcript from the worker. These checks do not verify the complete authenticated phone flow. For rollback, compare the live files with `gateway.pre20.py` and `route.pre20.conf` in the deployment directory first. Restoring those backups, validating nginx, restarting the gateway and reloading nginx removes the new speech routes. Leave unrelated sites and Ollama alone.

## Build and verification

From the repository root in PowerShell, with Flutter on PATH and dependencies installed

```powershell
Set-Location app
flutter analyze --no-pub
flutter test --no-pub --concurrency=2 --reporter expanded
```

Build 20 passed 234 tests and static analysis. Bundletool validated the manifest and bundle. Jarsigner verified the signature. The upload certificate matched build 19. The signed file is local and may be absent from another checkout.

- File from repository root — `app/build/Rozbook-1.7.1-20.aab`
- SHA-256 — `F0429AD3EE7A6AAC0039BACBB21C39E70749E2D3C96D44C76A13EB8AC15481A9`
- Private symbols — `app/build/symbols-20/`

For a production rebuild, follow the local production signing and configuration instructions in `docs/HANDOFF.md`. Supply the production SUPABASE_URL, SUPABASE_ANON_KEY and GOOGLE_WEB_CLIENT_ID defines, APP_VERSION=1.7.1 and FIREBASE_ENABLED=true. Use release mode, obfuscation and a version-specific split-debug-info directory. Check the pubspec version and build number. Leave ROZBOOK_VOICE_TEST unset and VOICE_USB_AI disabled. The production AI option checks the configured Supabase project. Keep symbols and mapping files private.

An AAB is for Play upload. A locally signed APK may fail to update a Play-signed installation. Protect existing ledger data and avoid uninstalling the user's Play copy just to try a build.

## Next checks before release

- Test a real signed-in Android device with Urdu and English audio. Check permission denial, unsupported offline Urdu, airplane mode, cancellation, timeout, busy server and editable transcript recovery.
- Try the Awais example, “Awais Islam ko do hazaar rupay diye” and “اویس اسلام سے دو ہزار روپے ملے”. Verify the person ledger and household balance after saving. Test multiple writable books and read-only access.
- Confirm the privacy notice and Play Data safety answers cover optional server audio processing. The original text-only disclosure is outdated for build 20.
- After release approval, verify the correct closed Alpha track and tester eligibility. Test the flexible update from an older Play install. Do not infer availability from a successful local build.

## Earlier records

- [Build 19 release notes and original verification](docs/ROZBOOK_1.7.0.md)
- [Build 20 changes and service checks](docs/ROZBOOK_1.7.1.md)
- [Isolated USB preview and parser examples](docs/ROZBOOK_VOICE.md)
- [Existing project handoff](docs/HANDOFF.md)

Older notes describe their own build dates. Use the build 20 sections above for current voice behavior and confirm live deployment state before making further changes.
