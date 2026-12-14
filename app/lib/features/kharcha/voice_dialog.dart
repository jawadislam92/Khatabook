import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/app_config.dart';
import '../../core/utils/money.dart';
import 'voice_parser.dart';

class VoiceDialog extends StatefulWidget {
  const VoiceDialog({super.key, required this.moneyIn});
  final bool moneyIn;
  @override
  State<VoiceDialog> createState() => _VoiceDialogState();
}

class _VoiceDialogState extends State<VoiceDialog> {
  static const channel = MethodChannel('rozbook/speech');
  final input = TextEditingController();
  bool offline = true, listening = false, thinking = false;
  String? language, error;
  List<VoiceEntry>? drafts;
  List<String> alternatives = [];
  bool recording = false;
  bool transcribing = false;
  bool unavailable = false;

  Future<void> recordAI() async {
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) {
      setState(
        () => error = tr(
          'Sign in to use AI speech.',
          'اے آئی کے لیے سائن ان کریں۔',
        ),
      );
      return;
    }
    setState(() {
      recording = true;
      error = null;
      drafts = null;
      alternatives = [];
    });
    try {
      final bytes = await channel
          .invokeMethod<Uint8List>('record')
          .timeout(const Duration(seconds: 30));
      if (!mounted || bytes == null) return;
      setState(() {
        recording = false;
        transcribing = true;
      });
      final lang = language == 'ur-PK' ? 'ur' : 'en';
      final req =
          http.Request(
              'POST',
              Uri.https(
                'books.sparkingasia.com',
                '/rozbook-ai/v1/speech/$lang',
              ),
            )
            ..followRedirects = false
            ..headers['Authorization'] = 'Bearer ${session.accessToken}'
            ..bodyBytes = bytes;
      final response = await req
          .send()
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 55));
      if (response.statusCode != 200) throw StateError('Unavailable');
      final text =
          jsonDecode(utf8.decode(response.bodyBytes))['text'] as String;
      if (!mounted) return;
      if (text.trim().isEmpty) throw StateError('Empty');
      input.text = text;
      parse();
    } catch (e) {
      if (!mounted) return;
      if (recording) await channel.invokeMethod<void>('cancel');
      if (!mounted) return;
      error = e is PlatformException && e.code == 'permission'
          ? tr(
              'Allow microphone access or type below.',
              'مائیک کی اجازت دیں یا لکھیں۔',
            )
          : tr(
              'Could not transcribe. Try again or type below.',
              'آواز سمجھ نہیں آئی۔ دوبارہ بولیں یا لکھیں۔',
            );
    } finally {
      if (mounted) {
        setState(() {
          recording = false;
          transcribing = false;
        });
      }
    }
  }

  bool get ur => Localizations.localeOf(context).languageCode == 'ur';
  String tr(String en, String u) => ur ? u : en;
  @override
  void dispose() {
    if (listening || recording) channel.invokeMethod<void>('cancel');
    input.dispose();
    super.dispose();
  }

  void parse() {
    final rows = parseVoice(
      input.text,
      now: DateTime.now(),
      moneyIn: widget.moneyIn,
    );
    setState(() {
      drafts = rows;
      error = rows == null
          ? tr(
              'Check each amount and item. Separate purchases with “and” or “aur”.',
              'رقم اور چیز چیک کریں۔ الگ خریداری کے درمیان اور لکھیں۔',
            )
          : null;
    });
  }

  Future<void> listen() async {
    setState(() {
      listening = true;
      alternatives = [];
      error = null;
      drafts = null;
    });
    try {
      final result = await channel
          .invokeMethod<Object>('listen', {
            'locale': language,
            'offline': offline,
          })
          .timeout(const Duration(seconds: 40));
      if (!mounted || result == null) return;
      final choices = result is List
          ? result.cast<String>()
          : [result as String];
      input.text = choices.first;
      alternatives = choices.skip(1).toList();
      parse();
    } catch (e) {
      if (!mounted) return;
      final code = e is PlatformException ? e.code : 'timeout';
      unavailable = offline && (code == 'offline' || code == 'unavailable');
      if (code == 'timeout') await channel.invokeMethod<void>('cancel');
      if (!mounted) return;
      error = switch (code) {
        'cancel' => null,
        'permission' => tr(
          'Allow microphone access in Settings or type below.',
          'مائیک کی اجازت دیں یا نیچے لکھیں۔',
        ),
        'offline' => tr(
          'This phone cannot recognize the selected language offline. Try Android speech or type below.',
          'اس فون پر منتخب زبان آف لائن دستیاب نہیں۔ اینڈرائیڈ کی آواز آزمائیں یا لکھیں۔',
        ),
        _ => tr(
          'No speech recognized. Retry or type below.',
          'آواز سمجھ نہیں آئی۔ دوبارہ بولیں یا لکھیں۔',
        ),
      };
    } finally {
      if (mounted) setState(() => listening = false);
    }
  }

  static const usb = bool.fromEnvironment('VOICE_USB_AI');
  static const remote =
      AppConfig.supabaseUrl == 'https://ohrnkvzemgfrxcuknamh.supabase.co';

  // Hints are display-only. Never apply model output to financial fields.
  Future<void> suggest() async {
    setState(() => thinking = true);
    try {
      final text = input.text.trim();
      final request =
          http.Request(
              'POST',
              Uri.parse(
                usb
                    ? 'http://127.0.0.1:18765/items'
                    : 'https://books.sparkingasia.com/rozbook-ai/v1/items',
              ),
            )
            ..followRedirects = false
            ..bodyBytes = utf8.encode(text);
      if (usb) {
        request.headers['X-Rozbook'] = 'voice';
      } else {
        final session = Supabase.instance.client.auth.currentSession;
        if (!remote || session == null) throw StateError('No session');
        request.headers['Authorization'] = 'Bearer ${session.accessToken}';
      }
      final response = await request
          .send()
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 48));
      if (response.statusCode != 200) throw StateError('Unavailable');
      final items = (jsonDecode(utf8.decode(response.bodyBytes)) as List)
          .whereType<String>()
          .where(
            (s) =>
                s.isNotEmpty &&
                s.length <= 60 &&
                !RegExp('[0-9۰-۹٠-٩]').hasMatch(s) &&
                text.toLowerCase().contains(s.toLowerCase()),
          )
          .take(8)
          .toList();
      if (!mounted) return;
      if (items.isEmpty) {
        setState(
          () => error = tr(
            'No item matched. Edit the text above.',
            'چیز نہیں ملی۔ اوپر عبارت درست کریں۔',
          ),
        );
        return;
      }
      setState(
        () => error =
            tr(
              'Possible items (check and edit the text above): ',
              'ممکنہ اشیاء، اوپر عبارت درست کریں: ',
            ) +
            items.join(' • '),
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => error = tr(
            'AI unavailable. Edit the text here and try again.',
            'اے آئی دستیاب نہیں۔ عبارت درست کر کے دوبارہ کوشش کریں۔',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => thinking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    language ??= ur ? 'ur-PK' : 'en-US';
    final busy = listening || thinking || recording || transcribing;
    return AlertDialog(
      title: Text(tr('Voice entry', 'بول کر لکھیں')),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'ur-PK', label: Text('اردو')),
                ButtonSegment(value: 'en-US', label: Text('English')),
              ],
              selected: {language!},
              showSelectedIcon: false,
              onSelectionChanged: busy
                  ? null
                  : (v) => setState(() {
                      language = v.first;
                      unavailable = false;
                      error = null;
                    }),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Offline speech', 'آف لائن آواز')),
              value: offline,
              onChanged: busy
                  ? null
                  : (v) => setState(() {
                      offline = v;
                      unavailable = false;
                      error = null;
                    }),
            ),
            if (!offline)
              Text(
                tr(
                  'Android may send audio to its speech provider.',
                  'اینڈرائیڈ آواز اپنی سروس کو بھیج سکتا ہے۔',
                ),
              ),
            if (unavailable)
              Text(
                tr(
                  'Android speech may send audio to its speech provider.',
                  'اینڈرائیڈ آواز اپنی سروس کو بھیج سکتا ہے۔',
                ),
              ),
            if (!recording && !transcribing)
              FilledButton.icon(
                onPressed: thinking
                    ? null
                    : listening
                    ? () => channel.invokeMethod<void>('cancel')
                    : unavailable
                    ? () {
                        offline = false;
                        unavailable = false;
                        listen();
                      }
                    : listen,
                icon: Icon(listening ? Icons.stop : Icons.mic),
                label: Text(
                  listening
                      ? tr('Listening… Cancel', 'سن رہے ہیں، منسوخ کریں')
                      : unavailable
                      ? tr('Use Android speech', 'اینڈرائیڈ سے بولیں')
                      : tr('Speak', 'بولیں'),
                ),
              ),
            if (remote && !listening) ...[
              OutlinedButton.icon(
                onPressed: transcribing || thinking
                    ? null
                    : recording
                    ? () => channel.invokeMethod<void>('stop')
                    : recordAI,
                icon: Icon(recording ? Icons.stop : Icons.auto_awesome),
                label: Text(
                  recording
                      ? tr('Stop and send', 'روک کر بھیجیں')
                      : transcribing
                      ? tr('Transcribing…', 'لکھ رہے ہیں…')
                      : tr('Speak with AI', 'اے آئی سے بولیں'),
                ),
              ),
              Text(
                tr(
                  'AI sends up to 12 seconds of audio to Rozbook for transcription when you stop or time runs out.',
                  'اے آئی بٹن دبانے پر ۱۲ سیکنڈ تک کی آواز رکنے پر روزبک سرور کو بھیجی جائے گی۔',
                ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              key: const Key('voice-text'),
              controller: input,
              enabled: !busy,
              minLines: 2,
              maxLines: 4,
              maxLength: 600,
              decoration: InputDecoration(
                labelText: tr('Speak or type', 'بولیں یا لکھیں'),
                hintText: tr(
                  '500 milk and 200 tea',
                  'پانچ سو کا دودھ اور دو سو کی چائے',
                ),
              ),
              onChanged: (_) => setState(() {
                alternatives = [];
                drafts = null;
                error = null;
              }),
            ),
            for (final alternative in alternatives)
              TextButton(
                onPressed: busy
                    ? null
                    : () {
                        input.text = alternative;
                        parse();
                      },
                child: Text(alternative),
              ),
            if (error != null) ...[
              Text(error!),
              if ((usb || remote) && input.text.trim().isNotEmpty) ...[
                if (!usb)
                  Text(
                    tr(
                      'Optional: send this text to Rozbook’s AI server for item names. No audio is sent to Rozbook.',
                      'اختیاری: اشیاء کے نام کے لیے صرف یہ عبارت روزبک کے اے آئی سرور پر بھیجیں۔ آواز نہیں بھیجی جائے گی۔',
                    ),
                  ),
                TextButton(
                  onPressed: busy || input.text.trim().isEmpty ? null : suggest,
                  child: Text(
                    thinking
                        ? '…'
                        : tr(
                            usb
                                ? 'Send text to Qwen via USB for item hints'
                                : 'Send text for AI hints',
                            usb
                                ? 'اشیاء کے لیے عبارت یو ایس بی سے قون کو بھیجیں'
                                : 'عبارت بھیجیں',
                          ),
                  ),
                ),
              ],
            ],
            if (drafts != null) ...[
              Text(
                tr(
                  'Review each entry before saving',
                  'ہر اندراج محفوظ کرنے سے پہلے چیک کریں',
                ),
              ),
              for (final d in drafts!)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(d.isIn ? Icons.south_west : Icons.north_east),
                  title: Text(d.item),
                  subtitle: Text(
                    '${d.transfer
                        ? tr('Choose person next', 'اگلے مرحلے میں شخص منتخب کریں')
                        : d.isIn
                        ? tr('Income', 'آمدنی')
                        : tr('Expense', 'خرچ')} • ${MaterialLocalizations.of(context).formatShortDate(d.date)}',
                  ),
                  trailing: Text(Money.format(d.paisa)),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel', 'منسوخ')),
        ),
        FilledButton(
          onPressed: busy
              ? null
              : drafts == null
              ? parse
              : () => Navigator.pop(context, drafts),
          child: Text(
            drafts == null ? tr('Parse', 'سمجھیں') : tr('Review', 'چیک کریں'),
          ),
        ),
      ],
    );
  }
}
