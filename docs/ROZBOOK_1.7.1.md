# Rozbook 1.7.1 (20) • Voice entry changes

## What changed since build 19

[Build 19](ROZBOOK_1.7.0.md) introduced the Kharcha microphone, Android speech, local parsing of Urdu, Roman Urdu and English, editable drafts, optional Qwen text hints and flexible Play updates. The original [voice notes](ROZBOOK_VOICE.md) describe that version. Its AI received text only. Android's first transcription could already contain the wrong name. The original flow produced household drafts. We cannot reconstruct the reported Rehman substitution without the original transcript.

- The main books screen now has a microphone for writable family books. Choose a book if several qualify. The family book header also opens voice entry directly. The existing money entry shortcut remains.
- Android speech can offer alternate transcripts. You can edit the text. When offline recognition is unavailable, choose Android speech, AI speech or typing. Android speech may use its provider online. Offline mode never silently switches to server transcription.
- Signed-in users can choose **Speak with AI** in English or Urdu. **Stop and send** or the 12-second limit sends the clip over HTTPS to Rozbook. Cancel before upload to discard the recording. You can still type Roman Urdu. The existing optional text hints use Qwen.
- The local parser recognizes common giving and receiving phrases. A detected transfer clears the previous person and requires a manual choice or creation of a person. The Save button identifies the chosen person. Check direction, book, amount and person before saving. Unknown phrasing can still be classified as a household entry. Cancel and enter manually if the preview type is wrong. Existing entries are unchanged.

## Server changes

The authenticated gateway on books.sparkingasia.com now accepts POST requests at /rozbook-ai/v1/speech/en and /rozbook-ai/v1/speech/ur. Audio is 16 kHz mono PCM16, at most 384,000 bytes. The new faster-whisper small worker runs on loopback port 18767 with one CPU and 2 GiB limits. The gateway shares one inference slot across speech and text, with a three-second per-user cooldown. The app and worker process clips in memory. Application request logging is disabled for these routes. No address book is uploaded for matching.

Source and service configuration live in ../deploy/rozbook-ai. The VPS has gateway.pre20.py and route.pre20.conf backups in /opt/rozbook-ai. Restoring them and restarting the gateway and reloading validated nginx configuration removes speech support. The dedicated rozbook-speech container can then be stopped.

## Checks and limits

All 234 Flutter tests passed, including English, Roman Urdu and Urdu transfer parsing and mandatory person selection. Flutter analysis was clean after lint fixes. Bundletool validated app/build/Rozbook-1.7.1-20.aab with package com.sparkingasia.duebook, version 1.7.1 and code 20. Jarsigner verified the signature and the upload certificate matches build 19.

The website returned 200 and both speech routes and the text endpoint returned 401 without credentials. A silent Urdu request to the worker returned empty text. Synthetic English speech took 4.87 seconds and returned “I have given 2,000 rupees to a wise Islam.” The amount was correct. The name was wrong. Never auto-select a ledger based on this output.

Before release, review the privacy notice and Play Data safety answers for optional audio processing. Test on a signed-in Android phone with a real Urdu recording and English names, with offline language support unavailable, and with the network off. Confirm the transfer preview blocks saving until a person is selected. This build has not been submitted to Play.
