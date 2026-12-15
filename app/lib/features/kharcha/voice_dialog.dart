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
  bool listening = false, thinking = false;
  String? error;

  /// Speech is English only: Google's Urdu speech mishears too often.
  /// Urdu speakers type Roman Urdu or Urdu below instead.
  static const language = 'en-US';
  List<VoiceEntry>? drafts;
  List<String> unclear = [];
  List<String> alternatives = [];

  /// The text before the last thing heard, so a different reading of the
  /// last sentence can replace only that sentence.
  String before = '';

  bool get ur => Localizations.localeOf(context).languageCode == 'ur';
  String tr(String en, String u) => ur ? u : en;
  @override
  void dispose() {
    if (listening) channel.invokeMethod<void>('cancel');
    input.dispose();
    super.dispose();
  }

  void parse() {
    final r = parseVoiceAll(
      input.text,
      now: DateTime.now(),
      moneyIn: widget.moneyIn,
    );
    setState(() {
      drafts = r.entries.isEmpty ? null : r.entries;
      unclear = r.unclear;
      error = r.unclear.isEmpty
          ? null
          : tr(
                  'Not understood, fix the text or it is left out: ',
                  'سمجھ نہیں آیا، عبارت درست کریں ورنہ یہ چھوڑ دیا جائے گا: ',
                ) +
                r.unclear.map((u) => '“$u”').join(' • ');
    });
  }

  Future<void> listen() async {
    setState(() {
      listening = true;
      alternatives = [];
      error = null;
    });
    try {
      final result = await channel
          .invokeMethod<Object>('listen', {
            'locale': language,
            'offline': false,
            // Keeps listening through pauses until Stop is tapped.
            'hold': true,
          })
          .timeout(const Duration(minutes: 3));
      if (!mounted || result == null) return;
      final choices = result is List
          ? result.cast<String>()
          : [result as String];
      // Each time adds to what was said before, on a new line.
      final old = input.text.trim();
      before = old.isEmpty ? '' : '$old\n';
      input.text = before + choices.first;
      alternatives = choices.skip(1).toList();
      parse();
    } catch (e) {
      if (!mounted) return;
      final code = e is PlatformException ? e.code : 'timeout';
      if (code == 'timeout') await channel.invokeMethod<void>('cancel');
      if (!mounted) return;
      error = switch (code) {
        'cancel' => null,
        'permission' => tr(
          'Allow microphone access in Settings or type below.',
          'مائیک کی اجازت دیں یا نیچے لکھیں۔',
        ),
        'offline' || 'unavailable' => tr(
          'Speech needs the internet and Google speech on this phone. Type below instead.',
          'آواز کے لیے انٹرنیٹ اور فون میں گوگل کی آواز ضروری ہے۔ نیچے لکھ دیں۔',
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
      final text = unclear.join('\n');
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
    final busy = listening || thinking;
    final said = input.text.trim().isNotEmpty;
    return AlertDialog(
      title: Text(tr('Voice entry', 'بول کر لکھیں')),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr(
                'Tap Speak and talk in English, for example “500 milk and 200 tea”. Take your time, then tap Stop.',
                'بولیں دبائیں اور انگریزی میں بولیں، جیسے “500 milk and 200 tea”۔ آرام سے بولیں، پھر روکیں دبائیں۔',
              ),
            ),
            Text(
              tr(
                'For Urdu, type below in Roman Urdu, like “500 doodh, Ali ko 1000 diye”.',
                'اردو کے لیے نیچے رومن اردو میں لکھیں، جیسے “500 doodh, Ali ko 1000 diye”۔',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const Key('voice-speak'),
              onPressed: thinking
                  ? null
                  : listening
                  ? () => channel.invokeMethod<void>('stop')
                  : listen,
              icon: Icon(listening ? Icons.stop : Icons.mic),
              label: Text(
                listening
                    ? tr(
                        'Listening… tap to Stop',
                        'سن رہے ہیں، روکنے کے لیے دبائیں',
                      )
                    : said
                    ? tr('Speak again', 'دوبارہ بولیں')
                    : tr('Speak', 'بولیں'),
              ),
            ),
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
                hintText: tr('500 milk and 200 tea', '500 doodh aur 200 chai'),
              ),
              onChanged: (_) => setState(() {
                alternatives = [];
                drafts = null;
                unclear = [];
                error = null;
              }),
            ),
            for (final alternative in alternatives)
              TextButton(
                onPressed: busy
                    ? null
                    : () {
                        input.text = before + alternative;
                        alternatives = [];
                        parse();
                      },
                child: Text(alternative),
              ),
            if (error != null) ...[
              Text(error!),
              if ((usb || remote) && unclear.isNotEmpty) ...[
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
                  'Found these. You can change each one next.',
                  'یہ ملے۔ اگلے مرحلے میں ہر ایک بدل سکتے ہیں۔',
                ),
              ),
              for (final d in drafts!)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(d.isIn ? Icons.south_west : Icons.north_east),
                  title: Text(d.item),
                  subtitle: Text(
                    '${d.transfer
                        ? tr('Pick the person next', 'اگلے مرحلے میں شخص منتخب کریں')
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
