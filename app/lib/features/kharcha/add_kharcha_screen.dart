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
import 'kind_widgets.dart';
import 'receipt_widgets.dart';

/// The one Add screen of a family book: money out or money in. For the house
/// it goes in the kharcha book against the budget. For a person it is an entry
/// on that person's page (I gave / I got) and the budget is not touched. Both
/// carry a type from the book's list and can carry an invoice.
class AddKharchaScreen extends ConsumerStatefulWidget {
  const AddKharchaScreen({
    super.key,
    required this.spaceId,
    this.isIn = false,
    this.existing,
    this.partyId,
    this.personOnly = false,
  });
  final String spaceId;
  final bool isIn;

  /// "I gave money to someone" or "I took money from someone": the house is
  /// not offered and a person must be picked before saving.
  final bool personOnly;

  /// Opens with this person chosen instead of the house.
  final String? partyId;

  /// Set when changing a row of the book.
  final Kharcha? existing;

  @override
  ConsumerState<AddKharchaScreen> createState() => _AddKharchaScreenState();
}

class _AddKharchaScreenState extends ConsumerState<AddKharchaScreen> {
  /// Null means the house (budget).
  late String? _partyId = widget.partyId;
  late bool _in = widget.existing?.isIn ?? widget.isIn;

  /// What was typed on the pad, for example "1250.5".
  String _typed = '';
  DateTime _date = DateTime.now();
  String? _kind;
  ReceiptFile? _receipt;

  /// The number pad behaves like a keyboard: open while the amount is being
  /// typed, closed by a tap anywhere else.
  late bool _padOpen = widget.existing == null;
  static const _padGroup = 'amount-pad';
  final _item = TextEditingController();
  bool _saving = false;
  bool _showItemError = false;

  /// "Pick the person" shows only after Save was tapped without one.
  bool _triedSave = false;

  /// Money with a person (I gave / I got) rather than house money.
  bool get _personMode => widget.personOnly || widget.partyId != null;

  bool get _isIn => _in;
  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _typed = typedFromPaisa(e.amountPaisa);
      _date = e.date;
      _item.text = e.item;
      _kind = e.kind;
    }
  }

  @override
  void dispose() {
    _item.dispose();
    super.dispose();
  }

  int get _paisa => paisaFromTyped(_typed) ?? 0;

  void _key(String d) {
    final t = _typed;
    final dot = t.indexOf('.');
    if (d == '.') {
      if (dot >= 0) return;
      setState(() => _typed = t.isEmpty ? '0.' : '$t.');
      return;
    }
    if (dot >= 0) {
      if (t.length - dot > 2) return;
    } else {
      if (t.length >= 9) return;
      if (t == '0') {
        setState(() => _typed = d);
        return;
      }
    }
    setState(() => _typed = t + d);
  }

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
    final balances =
        ref.watch(partyBalancesProvider(widget.spaceId)).value ??
        const <PartyBalance>[];
    final picked = balances.where((b) => b.party.id == _partyId).firstOrNull;
    final personMode = _personMode;
    final needPerson = personMode && _partyId == null && _triedSave;
    // While the phone keyboard is up, the number pad steps aside so the item
    // field stays in view. It comes back when the keyboard closes.
    final keyboardUp = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          editing
              ? l.kharchaEdit
              : personMode
              ? (_isIn ? l.tookFromSomeone : l.gaveToSomeone)
              : (_isIn ? l.kharchaMoneyIn : l.moneyOut),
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
                if (!editing) ...[
                  SegmentedButton<bool>(
                    key: const Key('dir-switch'),
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      selectedBackgroundColor: _color,
                      selectedForegroundColor: Colors.white,
                    ),
                    segments: [
                      ButtonSegment(
                        value: false,
                        icon: const Icon(Icons.north_east),
                        label: Text(
                          personMode ? l.iGaveMoney : l.moneyOut,
                          key: const Key('dir-out'),
                        ),
                      ),
                      ButtonSegment(
                        value: true,
                        icon: const Icon(Icons.south_west),
                        label: Text(
                          personMode ? l.iGotMoney : l.kharchaMoneyIn,
                          key: const Key('dir-in'),
                        ),
                      ),
                    ],
                    selected: {_in},
                    onSelectionChanged: (v) => setState(() {
                      _in = v.first;
                      // Spending types do not fit money in, and back.
                      if (!personMode) _kind = null;
                    }),
                  ),
                  const SizedBox(height: Tokens.s4),
                ],
                TapRegion(
                  groupId: _padGroup,
                  child: GestureDetector(
                    onTap: () {
                      FocusScope.of(context).unfocus();
                      setState(() => _padOpen = true);
                    },
                    child: _AmountBox(
                      focused: _padOpen && !keyboardUp,
                      typed: _typed,
                      color: _color,
                      big: simple,
                      label: l.amount,
                      hint: l.enterAmount,
                    ),
                  ),
                ),
                SizedBox(
                  height: 24,
                  child: _paisa < 100
                      ? null
                      : Padding(
                          padding: const EdgeInsets.only(top: Tokens.s1),
                          child: Text(
                            NumberWords.rupees(_paisa ~/ 100, lang),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: Tokens.s2),
                TextField(
                  key: const Key('kharcha-item'),
                  onTapOutside: (_) => FocusScope.of(context).unfocus(),
                  controller: _item,
                  maxLength: 120,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => FocusScope.of(context).unfocus(),
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) {
                    if (_showItemError) setState(() => _showItemError = false);
                  },
                  decoration: InputDecoration(
                    labelText: personMode
                        ? l.bookItemPerson
                        : (_isIn ? l.kharchaItemIn : l.kharchaItem),
                    hintText: personMode
                        ? null
                        : (_isIn ? l.kharchaItemInHint : l.kharchaItemHint),
                    errorText: _showItemError ? l.kharchaItemNeeded : null,
                  ),
                ),
                const SizedBox(height: Tokens.s4),
                if (!editing && personMode) ...[
                  Text(
                    l.personWho,
                    style: text.labelLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: Tokens.s2),
                  Wrap(
                    spacing: Tokens.s2,
                    runSpacing: Tokens.s2,
                    children: [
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
                  if (needPerson) ...[
                    const SizedBox(height: Tokens.s2),
                    Text(
                      l.voicePickPerson,
                      key: const Key('pick-person'),
                      style: text.bodyMedium?.copyWith(
                        color: scheme.error,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  if (picked != null) ...[
                    const SizedBox(height: Tokens.s2),
                    Text(
                      picked.balancePaisa > 0
                          ? l.personOwesYou(
                              picked.party.name,
                              Money.format(picked.balancePaisa),
                            )
                          : picked.balancePaisa < 0
                          ? l.youOwePerson(
                              picked.party.name,
                              Money.format(-picked.balancePaisa),
                            )
                          : l.personNothingDue(picked.party.name),
                      key: const Key('person-balance'),
                      style: text.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: picked.balancePaisa > 0
                            ? Tokens.get
                            : picked.balancePaisa < 0
                            ? Tokens.give
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: Tokens.s4),
                ],
                if (!personMode) ...[
                  const SizedBox(height: Tokens.s2),
                  Text(
                    l.kharchaType,
                    style: text.labelLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: Tokens.s2),
                  _isIn ? _incomeKinds(context) : _kinds(context),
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
                ...[
                  const SizedBox(height: Tokens.s4),
                  Text(
                    l.receiptTitle,
                    style: text.labelLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: Tokens.s2),
                  if (_receipt != null)
                    ReceiptChip(
                      file: _receipt!,
                      onRemove: () => setState(() => _receipt = null),
                    )
                  else
                    Wrap(
                      spacing: Tokens.s2,
                      runSpacing: Tokens.s2,
                      children: [
                        if (widget.existing?.hasReceipt ?? false)
                          OutlinedButton.icon(
                            icon: const Icon(Icons.receipt_long_outlined),
                            label: Text(l.receiptView),
                            onPressed: () =>
                                openReceipt(context, widget.existing!),
                          ),
                        OutlinedButton.icon(
                          key: const Key('receipt-attach'),
                          icon: const Icon(Icons.attach_file),
                          label: Text(
                            (widget.existing?.hasReceipt ?? false)
                                ? l.receiptReplace
                                : l.receiptAdd,
                          ),
                          onPressed: () async {
                            final f = await pickReceipt(context);
                            if (f != null && mounted) {
                              setState(() => _receipt = f);
                            }
                          },
                        ),
                      ],
                    ),
                ],
              ],
            ),
          ),
          // The pad and Save step aside while the phone keyboard is up;
          // tapping the amount box at the top brings them back.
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
                    if (_padOpen)
                      TapRegion(
                        groupId: _padGroup,
                        onTapOutside: (_) {
                          if (_padOpen) setState(() => _padOpen = false);
                        },
                        child: NumberPad(
                          decimal: true,
                          onDigit: _key,
                          onBackspace: () => setState(
                            () => _typed = _typed.isEmpty
                                ? ''
                                : _typed.substring(0, _typed.length - 1),
                          ),
                        ),
                      ),
                    const SizedBox(height: Tokens.s3),
                    TapRegion(
                      groupId: _padGroup,
                      child: FilledButton(
                        key: const Key('kharcha-save'),
                        style: FilledButton.styleFrom(
                          backgroundColor: _color,
                          minimumSize: const Size.fromHeight(52),
                        ),
                        onPressed: _paisa > 0 && !_saving ? _save : null,
                        child: Text(l.save),
                      ),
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
    final load = ref.watch(kharchaKindsProvider(widget.spaceId));
    final list = load.value;
    if (list == null) {
      return load.hasError
          ? TextButton.icon(
              icon: const Icon(Icons.refresh),
              label: Text(l.retry),
              onPressed: () =>
                  ref.invalidate(kharchaKindsProvider(widget.spaceId)),
            )
          : const LinearProgressIndicator();
    }
    if (list.isEmpty && _kind == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KindPresetPicker(spaceId: widget.spaceId),
          const SizedBox(height: Tokens.s2),
          _newKindChip(context),
        ],
      );
    }
    final names = {for (final k in list) k.name};
    return Wrap(
      spacing: Tokens.s2,
      runSpacing: Tokens.s2,
      children: [
        for (final k in list)
          GestureDetector(
            key: Key('kind-${k.name}'),
            onLongPress: () => manageKind(context, ref, k),
            child: ChoiceChip(
              label: Text(kindLabel(l, k.name)),
              selected: _kind == k.name,
              onSelected: (v) => setState(() => _kind = v ? k.name : null),
            ),
          ),
        // A row being changed may carry a type no longer in the list.
        if (_kind != null && !names.contains(_kind))
          ChoiceChip(
            label: Text(kindLabel(l, _kind)),
            selected: true,
            onSelected: (_) => setState(() => _kind = null),
          ),
        _newKindChip(context),
      ],
    );
  }

  /// Money in has its own short list; spending types do not fit it.
  static const incomeKinds = ['salary', 'gifts', 'refund', 'other'];

  Widget _incomeKinds(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Wrap(
      spacing: Tokens.s2,
      runSpacing: Tokens.s2,
      children: [
        for (final k in incomeKinds)
          ChoiceChip(
            key: Key('kind-$k'),
            label: Text(kindLabel(l, k)),
            selected: _kind == k,
            onSelected: (v) => setState(() => _kind = v ? k : null),
          ),
        // A row being changed may carry another type.
        if (_kind != null && !incomeKinds.contains(_kind))
          ChoiceChip(
            label: Text(kindLabel(l, _kind)),
            selected: true,
            onSelected: (_) => setState(() => _kind = null),
          ),
      ],
    );
  }

  Widget _newKindChip(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ActionChip(
      key: const Key('kind-new'),
      avatar: const Icon(Icons.add, size: 18),
      label: Text(l.kharchaNewType),
      onPressed: () async {
        final k = await addKind(context, ref, widget.spaceId);
        if (k != null && mounted) setState(() => _kind = k.name);
      },
    );
  }

  Future<void> _save() async {
    final l = AppLocalizations.of(context);
    final typed = _item.text.trim();
    // A picked type is enough to say what it was, so the note is optional.
    final item = typed.isNotEmpty || _kind == null
        ? typed
        : kindLabel(l, _kind);
    if (_personMode && _partyId == null) {
      setState(() => _triedSave = true);
      return;
    }
    if (item.isEmpty && _partyId == null) {
      setState(() => _showItemError = true);
      return;
    }
    setState(() => _saving = true);
    try {
      if (_partyId != null) {
        final ledger = ref.read(ledgerRepositoryProvider);
        final entry = await ledger.addEntry(
          NewEntry(
            spaceId: widget.spaceId,
            partyId: _partyId!,
            direction: _isIn ? EntryDirection.got : EntryDirection.gave,
            amountPaisa: _paisa,
            entryDate: _date,
            note: item,
          ),
        );
        if (_receipt != null) {
          try {
            final path = await ref
                .read(kharchaRepositoryProvider)
                .uploadEntryReceipt(widget.spaceId, entry.id, _receipt!);
            await ledger.setEntryReceipt(entry, path);
          } catch (_) {
            if (!mounted) return;
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(l.receiptUploadFailed)));
            context.pop();
            return;
          }
        }
      } else {
        final input = KharchaInput(
          isIn: _isIn,
          amountPaisa: _paisa,
          date: _date,
          item: item,
          kind: _kind,
        );
        final repo = ref.read(kharchaRepositoryProvider);
        final Kharcha row;
        if (widget.existing != null) {
          await repo.edit(widget.existing!.id, input);
          row = widget.existing!;
        } else {
          row = await repo.add(widget.spaceId, input);
        }
        if (_receipt != null) {
          try {
            await repo.attachReceipt(row, _receipt!);
          } catch (_) {
            if (!mounted) return;
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(l.receiptUploadFailed)));
            context.pop();
            return;
          }
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.savedAmount(Money.format(_paisa)))),
      );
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

/// The amount being typed, in a clear box with a label, or a hint when empty.
class _AmountBox extends StatelessWidget {
  const _AmountBox({
    required this.focused,
    required this.typed,
    required this.color,
    required this.big,
    required this.label,
    required this.hint,
  });
  final bool focused;
  final String typed;
  final Color color;
  final bool big;
  final String label;
  final String hint;

  String get _shown {
    final dot = typed.indexOf('.');
    final whole = dot < 0 ? typed : typed.substring(0, dot);
    final grouped = Money.groupDigits(int.tryParse(whole) ?? 0);
    return dot < 0 ? grouped : '$grouped${typed.substring(dot)}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final empty = typed.isEmpty;
    return InputDecorator(
      key: const Key('amount-box'),
      isFocused: focused,
      decoration: InputDecoration(
        labelText: label,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        prefixText: 'Rs ',
        prefixStyle: TextStyle(
          fontSize: big ? 26 : 22,
          fontWeight: FontWeight.w700,
          color: color,
          fontFamily: 'Roboto',
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Tokens.radius),
          borderSide: BorderSide(color: color, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Tokens.s4,
          vertical: Tokens.s3,
        ),
      ),
      child: Text(
        empty ? hint : _shown,
        maxLines: 1,
        style: TextStyle(
          fontSize: empty ? (big ? 24 : 20) : (big ? 34 : 30),
          fontWeight: empty ? FontWeight.w400 : FontWeight.w800,
          color: empty ? scheme.onSurfaceVariant : color,
          fontFamily: 'Roboto',
        ),
      ),
    );
  }
}
