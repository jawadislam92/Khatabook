import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/settings/app_settings.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../../core/utils/number_words.dart';
import '../../core/widgets/number_pad.dart';
import '../../l10n/app_localizations.dart';
import '../ledger/ledger_models.dart';
import '../ledger/ledger_repository.dart';
import '../ledger/party_form.dart';
import 'kharcha_labels.dart';
import 'kharcha_models.dart';
import 'kharcha_repository.dart';

/// Add kharcha (money out) or Paisa aaya (money in). For the house it goes in
/// the kharcha book against the budget. For a person it is an ordinary entry
/// on that person's page, so they pay it back, and the budget is not touched.
class AddKharchaScreen extends ConsumerStatefulWidget {
  const AddKharchaScreen({
    super.key,
    required this.spaceId,
    this.isIn = false,
    this.existing,
  });
  final String spaceId;
  final bool isIn;

  /// Set when changing a row of the book.
  final Kharcha? existing;

  @override
  ConsumerState<AddKharchaScreen> createState() => _AddKharchaScreenState();
}

class _AddKharchaScreenState extends ConsumerState<AddKharchaScreen> {
  /// Null means the house (budget).
  String? _partyId;
  String _digits = '';
  DateTime _date = DateTime.now();
  String? _kind;
  bool _ownKind = false;
  final _item = TextEditingController();
  final _own = TextEditingController();
  bool _saving = false;
  bool _showItemError = false;

  bool get _isIn => widget.existing?.isIn ?? widget.isIn;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _digits = '${e.amountPaisa ~/ 100}';
      _date = e.date;
      _item.text = e.item;
      _kind = e.kind;
      if (e.kind != null && !kharchaKinds.contains(e.kind)) {
        _ownKind = true;
        _own.text = e.kind!;
      }
    }
  }

  @override
  void dispose() {
    _item.dispose();
    _own.dispose();
    super.dispose();
  }

  int get _paisa => (int.tryParse(_digits) ?? 0) * 100;

  Color get _color => _isIn ? Tokens.get : Tokens.give;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final simple = ref.watch(appSettingsProvider).simpleMode;
    final lang = Localizations.localeOf(context).languageCode;
    final editing = widget.existing != null;
    final people = [
      for (final pb
          in ref.watch(partyBalancesProvider(widget.spaceId)).value ??
              const <PartyBalance>[])
        if (!pb.party.isCustomer) pb.party,
    ];
    final person = people.where((p) => p.id == _partyId).firstOrNull;
    final forHouse = _partyId == null;
    // While the phone keyboard is up, the number pad steps aside so the item
    // field stays in view. It comes back when the keyboard closes.
    final keyboardUp = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          editing ? l.kharchaEdit : (_isIn ? l.paisaAaya : l.addKharcha),
        ),
        backgroundColor: _color,
        foregroundColor: Colors.white,
        // The theme's title style is dark; this bar is coloured.
        titleTextStyle: Theme.of(context).appBarTheme.titleTextStyle
            ?.copyWith(color: Colors.white),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(Tokens.s4),
              children: [
                TextField(
                  key: const Key('kharcha-item'),
                  controller: _item,
                  maxLength: 120,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => FocusScope.of(context).unfocus(),
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) {
                    if (_showItemError) setState(() => _showItemError = false);
                  },
                  decoration: InputDecoration(
                    labelText: _isIn ? l.kharchaItemIn : l.kharchaItem,
                    hintText: _isIn ? l.kharchaItemInHint : l.kharchaItemHint,
                    errorText: _showItemError ? l.kharchaItemNeeded : null,
                  ),
                ),
                const SizedBox(height: Tokens.s4),
                if (!editing) ...[
                  Text(
                    _isIn ? l.kharchaFromWhom : l.kharchaFor,
                    style: text.labelLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: Tokens.s2),
                  Wrap(
                    spacing: Tokens.s2,
                    runSpacing: Tokens.s2,
                    children: [
                      ChoiceChip(
                        key: const Key('for-home'),
                        avatar: const Icon(Icons.home_outlined, size: 18),
                        label: Text(l.kharchaHome),
                        selected: forHouse,
                        onSelected: (_) => setState(() => _partyId = null),
                      ),
                      for (final p in people)
                        ChoiceChip(
                          label: Text(p.name),
                          selected: _partyId == p.id,
                          onSelected: (_) => setState(() => _partyId = p.id),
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
                            setState(() => _partyId = p.id);
                          }
                        },
                      ),
                    ],
                  ),
                  if (person != null) ...[
                    const SizedBox(height: Tokens.s2),
                    Text(
                      _isIn
                          ? l.kharchaFromPersonHelp(person.name)
                          : l.kharchaForPersonHelp(person.name),
                      style: text.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: Tokens.s4),
                ],
                if (forHouse && !_isIn) ...[
                  const SizedBox(height: Tokens.s2),
                  Text(
                    l.kharchaType,
                    style: text.labelLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: Tokens.s2),
                  _kinds(context),
                ],
                const SizedBox(height: Tokens.s3),
                OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text(friendlyDate(context, _date)),
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(2015),
                      lastDate: DateTime.now().add(const Duration(days: 1)),
                    );
                    if (d != null) setState(() => _date = d);
                  },
                ),
              ],
            ),
          ),
          if (!keyboardUp)
            Container(
              padding: const EdgeInsets.fromLTRB(
                Tokens.s4,
                Tokens.s2,
                Tokens.s4,
                Tokens.s4,
              ),
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border(top: BorderSide(color: scheme.outline)),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _digits.isEmpty
                          ? 'Rs 0'
                          : 'Rs ${Money.groupDigits(int.parse(_digits))}',
                      style: TextStyle(
                        fontSize: simple ? 40 : 36,
                        fontWeight: FontWeight.w800,
                        color: _color,
                        fontFamily: 'Roboto',
                      ),
                    ),
                    SizedBox(
                      height: 24,
                      child: _digits.isEmpty
                          ? null
                          : Text(
                              NumberWords.rupees(int.parse(_digits), lang),
                              style: text.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                    ),
                    NumberPad(
                      onDigit: (d) {
                        if (_digits.length >= 9) return;
                        if (_digits.isEmpty && d == '0') return;
                        setState(() => _digits += d);
                      },
                      onBackspace: () => setState(
                        () => _digits = _digits.isEmpty
                            ? ''
                            : _digits.substring(0, _digits.length - 1),
                      ),
                    ),
                    const SizedBox(height: Tokens.s3),
                    FilledButton(
                      key: const Key('kharcha-save'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _color,
                        minimumSize: const Size.fromHeight(52),
                      ),
                      onPressed: _paisa > 0 && !_saving ? _save : null,
                      child: Text(l.save),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _kinds(BuildContext context) {
    final l = AppLocalizations.of(context);
    final own = ref.watch(ownKindsProvider(widget.spaceId)).value ?? const [];
    return Wrap(
      spacing: Tokens.s2,
      runSpacing: Tokens.s2,
      children: [
        for (final k in [...kharchaKinds, ...own.take(8)])
          ChoiceChip(
            label: Text(kindLabel(l, k)),
            selected: !_ownKind && _kind == k,
            onSelected: (v) => setState(() {
              _ownKind = false;
              _kind = v ? k : null;
            }),
          ),
        ChoiceChip(
          avatar: const Icon(Icons.edit_outlined, size: 18),
          label: Text(l.kharchaOwnType),
          selected: _ownKind,
          onSelected: (v) => setState(() => _ownKind = v),
        ),
        if (_ownKind)
          TextField(
            controller: _own,
            maxLength: 40,
            autofocus: true,
            decoration: InputDecoration(hintText: l.kharchaOwnTypeHint),
          ),
      ],
    );
  }

  Future<void> _save() async {
    final l = AppLocalizations.of(context);
    final item = _item.text.trim();
    if (item.isEmpty) {
      setState(() => _showItemError = true);
      return;
    }
    setState(() => _saving = true);
    try {
      if (_partyId != null) {
        await ref
            .read(ledgerRepositoryProvider)
            .addEntry(
              NewEntry(
                spaceId: widget.spaceId,
                partyId: _partyId!,
                direction: _isIn ? EntryDirection.got : EntryDirection.gave,
                amountPaisa: _paisa,
                entryDate: _date,
                note: item,
              ),
            );
      } else {
        final input = KharchaInput(
          isIn: _isIn,
          amountPaisa: _paisa,
          date: _date,
          item: item,
          kind: _isIn ? null : (_ownKind ? _own.text : _kind),
        );
        final repo = ref.read(kharchaRepositoryProvider);
        if (widget.existing != null) {
          await repo.edit(widget.existing!.id, input);
        } else {
          await repo.add(widget.spaceId, input);
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.saved)));
      context.pop();
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.errorGeneric)));
      }
    }
  }
}
