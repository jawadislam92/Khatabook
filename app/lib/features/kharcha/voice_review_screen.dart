import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../../l10n/app_localizations.dart';
import '../ledger/ledger_models.dart';
import '../ledger/ledger_repository.dart';
import '../ledger/party_form.dart';
import 'kharcha_labels.dart';
import 'kharcha_models.dart';
import 'kharcha_repository.dart';
import 'voice_dialog.dart';
import 'voice_parser.dart';

/// One spoken entry while it is being checked. Nothing is saved until the
/// person taps Save all.
class VoiceDraft {
  VoiceDraft(VoiceEntry e, {this.business = false})
    : transfer = e.transfer,
      isIn = e.isIn,
      paisa = e.paisa,
      item = e.transfer ? '' : e.item,
      heard = e.item,
      date = e.date,
      kind = e.kind;

  /// Money given to or got from someone. The person is never guessed from
  /// what was heard: they must be picked.
  final bool transfer;

  /// A business book has no house budget: every entry is with a person or
  /// a customer.
  final bool business;

  /// What speech heard, shown to help pick the right person.
  final String heard;
  bool isIn;
  int paisa;
  String item;
  DateTime date;
  String? kind;

  /// Null means the house (budget).
  String? partyId;

  bool get needsPerson => (transfer || business) && partyId == null;
  bool get ready =>
      paisa > 0 && !needsPerson && (partyId != null || item.trim().isNotEmpty);
}

/// Every entry from one or more voice turns, in one list. Each card can be
/// changed or removed; Save all writes them in order.
class VoiceReviewScreen extends ConsumerStatefulWidget {
  const VoiceReviewScreen({
    super.key,
    required this.spaceId,
    required this.entries,
    this.moneyIn = false,
    this.business = false,
  });
  final String spaceId;
  final List<VoiceEntry> entries;
  final bool moneyIn;
  final bool business;

  @override
  ConsumerState<VoiceReviewScreen> createState() => _VoiceReviewScreenState();
}

class _VoiceReviewScreenState extends ConsumerState<VoiceReviewScreen> {
  late final _drafts = [
    for (final e in widget.entries) VoiceDraft(e, business: widget.business),
  ];

  /// Types this book has. A type guessed from speech that the book does not
  /// have is not shown and not saved.
  Set<String> get _kinds => {
    for (final k
        in ref.watch(kharchaKindsProvider(widget.spaceId)).value ??
            const <KharchaType>[])
      k.name,
  };
  bool _saving = false;

  List<Party> get _people => [
    for (final pb
        in ref.watch(partyBalancesProvider(widget.spaceId)).value ??
            const <PartyBalance>[])
      if (widget.business || !pb.party.isCustomer) pb.party,
  ];

  Future<void> _speakMore() async {
    final more = await showDialog<List<VoiceEntry>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => VoiceDialog(moneyIn: widget.moneyIn),
    );
    if (!mounted || more == null) return;
    setState(
      () => _drafts.addAll(
        more.map((e) => VoiceDraft(e, business: widget.business)),
      ),
    );
  }

  Future<bool> _confirmLeave() async {
    if (_drafts.isEmpty) return true;
    final l = AppLocalizations.of(context);
    final leave = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.voiceDiscardTitle),
        content: Text(l.voiceDiscardBody(_drafts.length)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(l.voiceKeepChecking),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(l.voiceDiscard),
          ),
        ],
      ),
    );
    return leave ?? false;
  }

  Future<void> _saveAll() async {
    final l = AppLocalizations.of(context);
    final kinds = {
      for (final k
          in ref.read(kharchaKindsProvider(widget.spaceId)).value ??
              const <KharchaType>[])
        k.name,
    };
    setState(() => _saving = true);
    var saved = 0;
    try {
      while (_drafts.isNotEmpty) {
        final d = _drafts.first;
        final kind = !widget.business && kinds.contains(d.kind) ? d.kind : null;
        if (d.partyId != null) {
          await ref
              .read(ledgerRepositoryProvider)
              .addEntry(
                NewEntry(
                  spaceId: widget.spaceId,
                  partyId: d.partyId!,
                  direction: d.isIn ? EntryDirection.got : EntryDirection.gave,
                  amountPaisa: d.paisa,
                  entryDate: d.date,
                  note: d.item.trim(),
                  kind: kind,
                ),
              );
        } else {
          await ref
              .read(kharchaRepositoryProvider)
              .add(
                widget.spaceId,
                KharchaInput(
                  isIn: d.isIn,
                  amountPaisa: d.paisa,
                  date: d.date,
                  item: d.item.trim(),
                  kind: kind,
                ),
              );
        }
        saved++;
        if (mounted) setState(() => _drafts.removeAt(0));
      }
      if (mounted) Navigator.of(context).pop(saved);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            saved == 0
                ? l.errorGeneric
                : '${l.voiceSavedSome(saved)} ${l.errorGeneric}',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final people = _people;
    final ok = _drafts.isNotEmpty && _drafts.every((d) => d.ready);
    return PopScope(
      canPop: _drafts.isEmpty || _saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) {
          Navigator.of(context).pop(0);
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l.voiceCheckTitle)),
        body: _drafts.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(Tokens.s4),
                  child: Text(l.voiceNoEntries, textAlign: TextAlign.center),
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(Tokens.s4),
                children: [
                  Text(l.voiceCheckHelp),
                  const SizedBox(height: Tokens.s3),
                  for (var i = 0; i < _drafts.length; i++)
                    _card(context, i, people),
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
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('voice-more'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    icon: const Icon(Icons.mic),
                    label: Text(l.voiceSpeakMore),
                    onPressed: _saving ? null : _speakMore,
                  ),
                ),
                const SizedBox(width: Tokens.s3),
                Expanded(
                  child: FilledButton(
                    key: const Key('voice-save-all'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: ok && !_saving ? _saveAll : null,
                    child: _saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(l.voiceSaveAll(_drafts.length)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(BuildContext context, int i, List<Party> people) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final d = _drafts[i];
    final color = d.isIn ? Tokens.get : Tokens.give;
    final person = people.where((p) => p.id == d.partyId).firstOrNull;
    final who = d.needsPerson
        ? (d.transfer ? l.voicePickPerson : l.voicePickOrRemove)
        : person?.name ?? l.kharchaHome;
    final title = d.item.trim().isNotEmpty
        ? d.item.trim()
        : person?.name ??
              (d.transfer || d.business ? '“${d.heard}”' : l.kharchaItemNeeded);
    return Card(
      key: Key('voice-card-$i'),
      margin: const EdgeInsets.only(bottom: Tokens.s3),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: d.ready ? scheme.outlineVariant : scheme.error,
          width: d.ready ? 1 : 2,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _saving ? null : () => _edit(i),
        child: Padding(
          padding: const EdgeInsets.all(Tokens.s3),
          child: Row(
            children: [
              Icon(d.isIn ? Icons.south_west : Icons.north_east, color: color),
              const SizedBox(width: Tokens.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      [
                        who,
                        if (!widget.business && _kinds.contains(d.kind))
                          kindLabel(l, d.kind),
                        friendlyDate(context, d.date),
                      ].join(' · '),
                      style: TextStyle(
                        color: d.needsPerson
                            ? scheme.error
                            : scheme.onSurfaceVariant,
                        fontWeight: d.needsPerson ? FontWeight.w600 : null,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                Money.format(d.paisa),
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(color: color, fontWeight: FontWeight.w700),
              ),
              IconButton(
                tooltip: l.voiceRemove,
                icon: const Icon(Icons.close),
                onPressed: _saving
                    ? null
                    : () => setState(() => _drafts.removeAt(i)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _edit(int i) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _DraftSheet(spaceId: widget.spaceId, draft: _drafts[i]),
    );
    if (mounted) setState(() {});
  }
}

/// Change one entry: direction, amount, what it was, for whom, type, date.
class _DraftSheet extends ConsumerStatefulWidget {
  const _DraftSheet({required this.spaceId, required this.draft});
  final String spaceId;
  final VoiceDraft draft;

  @override
  ConsumerState<_DraftSheet> createState() => _DraftSheetState();
}

class _DraftSheetState extends ConsumerState<_DraftSheet> {
  VoiceDraft get d => widget.draft;
  late final _amount = TextEditingController(text: typedFromPaisa(d.paisa));
  late final _item = TextEditingController(text: d.item);

  @override
  void dispose() {
    _amount.dispose();
    _item.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final people = [
      for (final pb
          in ref.watch(partyBalancesProvider(widget.spaceId)).value ??
              const <PartyBalance>[])
        if (d.business || !pb.party.isCustomer) pb.party,
    ];
    final kinds = d.business
        ? const <KharchaType>[]
        : ref.watch(kharchaKindsProvider(widget.spaceId)).value ?? [];
    final color = d.isIn ? Tokens.get : Tokens.give;
    final label = TextStyle(color: scheme.onSurfaceVariant);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            Tokens.s4,
            0,
            Tokens.s4,
            Tokens.s4,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<bool>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: color,
                  selectedForegroundColor: Colors.white,
                ),
                segments: [
                  ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.north_east),
                    label: Text(l.moneyOut),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: const Icon(Icons.south_west),
                    label: Text(l.kharchaMoneyIn),
                  ),
                ],
                selected: {d.isIn},
                onSelectionChanged: (v) => setState(() => d.isIn = v.first),
              ),
              const SizedBox(height: Tokens.s3),
              TextField(
                key: const Key('draft-amount'),
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: text.headlineSmall?.copyWith(color: color),
                decoration: InputDecoration(
                  labelText: l.amount,
                  prefixText: 'Rs ',
                ),
                onChanged: (v) =>
                    setState(() => d.paisa = paisaFromTyped(v.trim()) ?? 0),
              ),
              const SizedBox(height: Tokens.s3),
              TextField(
                key: const Key('draft-item'),
                controller: _item,
                maxLength: 120,
                decoration: InputDecoration(
                  labelText: d.partyId != null || d.transfer || d.business
                      ? l.bookItemPerson
                      : (d.isIn ? l.kharchaItemIn : l.kharchaItem),
                  errorText:
                      !d.transfer &&
                          !d.business &&
                          d.partyId == null &&
                          d.item.trim().isEmpty
                      ? l.kharchaItemNeeded
                      : null,
                ),
                onChanged: (v) => setState(() => d.item = v),
              ),
              if (d.transfer || d.business) ...[
                if (d.transfer)
                  Text(
                    l.voiceHeard(d.heard),
                    style: text.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                Text(
                  l.voicePickPerson,
                  style: text.titleMedium?.copyWith(
                    color: d.needsPerson ? scheme.error : null,
                  ),
                ),
                const SizedBox(height: Tokens.s2),
              ],
              Text(d.isIn ? l.kharchaFromWhom : l.kharchaFor, style: label),
              const SizedBox(height: Tokens.s2),
              Wrap(
                spacing: Tokens.s2,
                runSpacing: Tokens.s2,
                children: [
                  if (!d.transfer && !d.business)
                    ChoiceChip(
                      avatar: const Icon(Icons.home_outlined, size: 18),
                      showCheckmark: false,
                      label: Text(l.kharchaHome),
                      selected: d.partyId == null,
                      onSelected: (_) => setState(() => d.partyId = null),
                    ),
                  for (final p in people)
                    ChoiceChip(
                      label: Text(p.name),
                      selected: d.partyId == p.id,
                      onSelected: (_) => setState(() => d.partyId = p.id),
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.person_add_alt_1, size: 18),
                    label: Text(l.newPerson),
                    onPressed: () async {
                      final p = await showPartyForm(
                        context,
                        ref,
                        spaceId: widget.spaceId,
                      );
                      if (p != null && mounted) {
                        setState(() => d.partyId = p.id);
                      }
                    },
                  ),
                ],
              ),
              if (kinds.isNotEmpty) ...[
                const SizedBox(height: Tokens.s3),
                Text(l.kharchaType, style: label),
                const SizedBox(height: Tokens.s2),
                Wrap(
                  spacing: Tokens.s2,
                  runSpacing: Tokens.s2,
                  children: [
                    for (final k in kinds)
                      ChoiceChip(
                        label: Text(kindLabel(l, k.name)),
                        selected: d.kind == k.name,
                        onSelected: (v) =>
                            setState(() => d.kind = v ? k.name : null),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: Tokens.s3),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(friendlyDate(context, d.date)),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: d.date,
                    firstDate: DateTime(2015),
                    lastDate: DateTime.now().add(const Duration(days: 1)),
                  );
                  if (picked != null) setState(() => d.date = picked);
                },
              ),
              const SizedBox(height: Tokens.s4),
              FilledButton(
                key: const Key('draft-done'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: () => Navigator.pop(context),
                child: Text(l.done),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Voice entry for a business Ledger: speak, then check every entry in one
/// list. Each one needs a person or customer.
Future<void> startBusinessVoice(BuildContext context, String spaceId) async {
  final batch = await showDialog<List<VoiceEntry>>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const VoiceDialog(moneyIn: false),
  );
  if (!context.mounted || batch == null || batch.isEmpty) return;
  final saved = await Navigator.of(context).push<int>(
    MaterialPageRoute(
      builder: (_) =>
          VoiceReviewScreen(spaceId: spaceId, entries: batch, business: true),
    ),
  );
  if (!context.mounted || saved == null || saved == 0) return;
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).saved)));
}
