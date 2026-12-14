# Rozbook 1.7.0 (19) • Closed Alpha candidate

Prepared locally on December 15, 2026. No Play upload, rollout, website APK update or version tag.

## Play release notes

Add expenses by voice in Kharcha. Speak Urdu or English, or type Roman Urdu. Review each item and amount before saving. Optional AI hints help identify items. Future Play updates can download while you keep using Rozbook.

## Verification

- Android package com.sparkingasia.duebook. Minimum SDK 24, target 36. Production Supabase endpoint and publishable key, Firebase enabled, USB preview endpoint absent.
- 229 Flutter tests passed. Static analysis clean. Google bundletool 1.18.3 validated the AAB. JDK jarsigner verified the signature. JarFile verified all 598 non-metadata payload entries. The same self-signed upload certificate, absent timestamp and streaming ZIP warnings appear on the prior Alpha 18 bundle.
- Signing certificate SHA-256 C0:CC:22:B3:6F:51:D6:6D:49:7E:0E:EA:71:04:06:4B:8B:C3:FF:BD:14:0A:7C:BE:93:97:88:72:72:EC:CB:BA
- AAB SHA-256 89E720C6FA5EC247ADCDE50FDB3593785CCE47782866E4D2011F5511D57BA2DF

## Service and remaining device checks

The existing books HTTPS virtual host routes only /rozbook-ai/v1/items to the loopback systemd service rozbook-ai. The gateway checks the Rozbook Supabase session, then asks private Ollama for item names only. Missing and invalid credentials returned 401. A separate test process using a simulated identity with real Qwen returned milk and tea, then 429 on immediate retry. No real tester credentials were used.

Before rollout, test a real signed-in session, Urdu speech on a supported Android phone and denied microphone access. Offline transcription needs Android 12+ and device language support. With offline speech disabled Android may process speech remotely. AI hints send transcript text only after a separate user tap. Review privacy disclosures and Play Data safety answers for this change.

Build 18 receives 19 through Google Play as usual. The flexible update banner first ships in 19 and requires a newer eligible Play release to verify a live download and restart. Website APK installs retain their existing updater.

Keep symbols and mapping private. The only Play upload file is the signed .aab.
