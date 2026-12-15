import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/theme/tokens.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../../l10n/app_localizations.dart';
import '../kharcha/speech.dart';
import 'job_voice.dart';

/// "Speak a job": six short questions, one at a time. Each answer can be
/// spoken (until Stop) or typed. The answers fill the New job form; nothing
/// is saved here.
class JobVoiceScreen extends StatefulWidget {
  const JobVoiceScreen({super.key, this.team = const []});

  /// Team member names, to show who was understood.
  final List<String> team;

  @override
  State<JobVoiceScreen> createState() => _JobVoiceScreenState();
}

class _JobVoiceScreenState extends State<JobVoiceScreen> {
  static const _count = 6;
  final _answers = List.generate(_count, (_) => TextEditingController());
  int _step = 0;
  bool _listening = false;
  String? _error;

  @override
  void dispose() {
    if (_listening) cancelListening();
    for (final c in _answers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _speak() async {
    if (_listening) {
      await stopListening();
      return;
    }
    final l = AppLocalizations.of(context);
    final step = _step;
    setState(() {
      _listening = true;
      _error = null;
    });
    try {
      final heard = await listenUntilStop();
      if (!mounted) return;
      final c = _answers[step];
      c.text = c.text.trim().isEmpty ? heard : '${c.text.trim()} $heard';
    } on PlatformException catch (e) {
      if (mounted && e.code != 'cancel') {
        _error = e.code == 'permission'
            ? Localizations.localeOf(context).languageCode == 'ur'
                  ? 'مائیک کی اجازت دیں یا نیچے لکھیں۔'
                  : 'Allow microphone access in Settings or type below.'
            : l.jobVoiceNoSpeech;
      }
    } catch (_) {
      if (mounted) _error = l.jobVoiceNoSpeech;
    } finally {
      if (mounted) setState(() => _listening = false);
    }
  }

  void _go(int step) {
    if (_listening) cancelListening();
    if (step >= _count) {
      Navigator.of(context).pop(
        JobAnswers(
          customer: _answers[0].text.trim(),
          work: _answers[1].text.trim(),
          when: _answers[2].text.trim(),
          team: _answers[3].text.trim(),
          address: _answers[4].text.trim(),
          price: _answers[5].text.trim(),
        ),
      );
      return;
    }
    setState(() {
      _step = step;
      _error = null;
    });
  }

  /// What the app made of the answer, so a mistake shows before the form.
  String? _understood(AppLocalizations l) {
    final a = _answers[_step].text.trim();
    if (a.isEmpty) return null;
    final locale = Localizations.localeOf(context).toString();
    switch (_step) {
      case 2:
        final w = parseSpokenWhen(a, DateTime.now());
        return w == null
            ? l.jobVoiceNotUnderstood
            : l.jobVoiceUnderstood(
                '${DateFormat.MMMEd(locale).format(w)}, ${clockTime(context, w)}',
              );
      case 3:
        final names = namesSaid(a, widget.team);
        return names.isEmpty
            ? l.jobVoiceNotUnderstood
            : l.jobVoiceUnderstood(names.join(', '));
      case 5:
        final p = parseSpokenAmount(a);
        return p == null
            ? l.jobVoiceNotUnderstood
            : l.jobVoiceUnderstood('Rs ${Money.format(p)}');
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final questions = [
      (l.jobQCustomer, l.jobQCustomerHint),
      (l.jobQWork, l.jobQWorkHint),
      (l.jobQWhen, l.jobQWhenHint),
      (l.jobQTeam, l.jobQTeamHint),
      (l.jobQAddress, l.jobQAddressHint),
      (l.jobQPrice, l.jobQPriceHint),
    ];
    final (question, hint) = questions[_step];
    final last = _step == _count - 1;
    final understood = _understood(l);
    return Scaffold(
      appBar: AppBar(title: Text(l.jobVoiceTitle)),
      body: ListView(
        padding: const EdgeInsets.all(Tokens.s4),
        children: [
          LinearProgressIndicator(value: (_step + 1) / _count),
          const SizedBox(height: Tokens.s3),
          Text(l.jobVoiceStep(_step + 1, _count), style: text.labelLarge),
          const SizedBox(height: Tokens.s2),
          Text(
            question,
            key: const Key('job-voice-question'),
            style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: Tokens.s2),
          Text(l.jobVoiceHow, style: text.bodyMedium),
          const SizedBox(height: Tokens.s4),
          FilledButton.icon(
            key: const Key('job-voice-speak'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(64),
              backgroundColor: _listening ? Tokens.give : null,
            ),
            onPressed: _speak,
            icon: Icon(_listening ? Icons.stop : Icons.mic, size: 28),
            label: Text(_listening ? l.jobVoiceStop : l.jobVoiceSpeak),
          ),
          const SizedBox(height: Tokens.s4),
          TextField(
            key: const Key('job-voice-answer'),
            controller: _answers[_step],
            enabled: !_listening,
            minLines: 1,
            maxLines: 4,
            keyboardType: _step == 5 ? TextInputType.text : null,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: l.jobVoiceAnswer,
              hintText: hint,
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (_error != null) ...[
            const SizedBox(height: Tokens.s2),
            Text(_error!, style: TextStyle(color: scheme.error)),
          ],
          if (understood != null) ...[
            const SizedBox(height: Tokens.s2),
            Text(
              understood,
              key: const Key('job-voice-understood'),
              style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Tokens.s4,
            Tokens.s2,
            Tokens.s4,
            Tokens.s4,
          ),
          child: Row(
            children: [
              if (_step > 0)
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: () => _go(_step - 1),
                    child: Text(l.jobVoiceBack),
                  ),
                ),
              if (_step > 0) const SizedBox(width: Tokens.s3),
              Expanded(
                child: OutlinedButton(
                  key: const Key('job-voice-skip'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: () {
                    _answers[_step].clear();
                    _go(_step + 1);
                  },
                  child: Text(l.jobVoiceSkip),
                ),
              ),
              const SizedBox(width: Tokens.s3),
              Expanded(
                flex: 2,
                child: FilledButton(
                  key: const Key('job-voice-next'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: () => _go(_step + 1),
                  child: Text(last ? l.jobVoiceFill : l.jobVoiceNext),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
