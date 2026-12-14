# Rozbook Voice Android preview

Install Rozbook-Voice.apk alongside Rozbook. The package is com.sparkingasia.duebook.voicetest. It starts with a sample account, no cloud sign-in, and memory-only transactions. Closing the process clears those transactions.

1. Open Family, then Money out, then the microphone. The monthly Kharcha screen also has a microphone beside settings.
2. Choose اردو for Urdu speech or English. Tap Speak and allow microphone access. Offline speech needs Android 12 or later and support for the chosen language on the device. When unavailable, type or paste text, including Roman Urdu. Turning off Offline speech lets Android use its default recognizer, which may send audio to its provider.
3. Try “Dhai sau ki chai aur do hazaar ka petrol”, “آج پانچ سو روپے کا دودھ لیا”, or “I spent 500 on milk and 200 on tea”. For typed input, tap Parse. Check the transcript and tap Review.
4. Verify direction, item, amount, date and category. Save once per entry. Leaving the screen discards remaining drafts. Saved rows stay in the preview until process exit.

The parser treats kal and کل as yesterday for completed purchases. State the date in the form if uncertain. Use separate clauses for purchases. Quantities, loan instructions, uncommon number spellings and future spending may need manual entry. Categories are preselected only when present in the current book.

## Optional Qwen item hints

The preview can request item names after an unsuccessful parse. This is for a single USB-connected test phone on the paired Windows PC. Enable USB debugging and authorize that PC, then run from the project root in PowerShell:

    python app/tool/voice_helper.py

Tap the Qwen button only for text you want sent to the private VPS. The helper forwards text through SSH to local Ollama. It never forwards audio. Hints are advisory. Edit the transcript and parse again. Ctrl+C stops the helper and removes the USB mapping. Turn off USB debugging when finished. Offline parsing needs no helper.

## Build the isolated preview

From the app folder with the project Flutter SDK on PATH:

    $env:ROZBOOK_VOICE_TEST='1'
    try {
      flutter build apk --release --target=tool/voice_preview.dart --dart-define=VOICE_USB_AI=true
    } finally {
      Remove-Item Env:ROZBOOK_VOICE_TEST
    }

Use the generated build/app/outputs/flutter-apk/app-release.apk. Do not pass production credentials. Standard builds include the microphone and local parser. The USB helper UI is opt-in for testing.

    flutter test test/voice_parser_test.dart test/kharcha_test.dart
