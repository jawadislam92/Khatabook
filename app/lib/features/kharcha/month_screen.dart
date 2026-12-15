import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/tokens.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/load_error.dart';
import '../../l10n/app_localizations.dart';
import '../auth/auth_repository.dart';
import '../spaces/spaces_repository.dart';
import 'book_row_tile.dart';
import 'budget_card.dart';
import 'kharcha_labels.dart';
import 'kharcha_models.dart';
import 'kharcha_repository.dart';
import 'month_report.dart';
import 'receipt_widgets.dart';

/// One month of the kharcha book: totals, every row, spending by type, and
/// what was bought for other people. Shared as a PDF or a message.
class KharchaMonthScreen extends ConsumerStatefulWidget {
  const KharchaMonthScreen({super.key, required this.spaceId, this.month});
  final String spaceId;
  final DateTime? month;

  @override
  ConsumerState<KharchaMonthScreen> createState() => _KharchaMonthScreenState();
}

class _KharchaMonthScreenState extends ConsumerState<KharchaMonthScreen> {
  late DateTime _month = monthOf(widget.month ?? DateTime.now());
  bool _sharing = false;

  Space? get _space => ref
      .watch(mySpacesProvider)
      .value
      ?.where((s) => s.id == widget.spaceId)
      .firstOrNull;

  bool get _manager =>
      _space != null &&
      (_space!.myRole == MemberRole.owner ||
          _space!.myRole == MemberRole.manager);

  bool get _canAdd => _space != null && _space!.myRole != MemberRole.viewer;

  void _go(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final key = (widget.spaceId, _month);
    final load = ref.watch(kharchaReportProvider(key));
    final thisMonth = monthOf(DateTime.now());
    return Scaffold(
      appBar: AppBar(
        title: Text(l.kharchaBook),
        actions: [
          if (_canAdd &&
              !kIsWeb &&
              defaultTargetPlatform == TargetPlatform.android)
            IconButton(
              tooltip: Localizations.localeOf(context).languageCode == 'ur'
                  ? 'بول کر لکھیں'
                  : 'Voice entry',
              icon: const Icon(Icons.mic),
              onPressed: () =>
                  context.push('/space/${widget.spaceId}/kharcha/add?voice=1'),
            ),
          if (_manager)
            IconButton(
              tooltip: l.kharchaSettings,
              icon: const Icon(Icons.tune),
              onPressed: () =>
                  context.push('/space/${widget.spaceId}/kharcha/settings'),
            ),
          PopupMenuButton<String>(
            key: const Key('kharcha-share'),
            tooltip: l.kharchaShare,
            icon: _sharing
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.ios_share),
            enabled: load.hasValue && !_sharing,
            onSelected: (v) => _share(v == 'pdf'),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'pdf',
                child: ListTile(
                  leading: const Icon(Icons.picture_as_pdf_outlined),
                  title: Text(l.sharePdf),
                ),
              ),
              PopupMenuItem(
                value: 'text',
                child: ListTile(
                  leading: const Icon(Icons.chat_outlined),
                  title: Text(l.kharchaShareText),
                ),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: _canAdd
          ? FloatingActionButton.extended(
              heroTag: 'add-kharcha',
              backgroundColor: Tokens.give,
              foregroundColor: Colors.white,
              onPressed: () =>
                  context.push('/space/${widget.spaceId}/kharcha/add'),
              icon: const Icon(Icons.add),
              label: Text(l.addKharcha),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Tokens.s2),
            child: Row(
              children: [
                IconButton(
                  key: const Key('month-back'),
                  tooltip: l.monthPrevious,
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => _go(-1),
                ),
                Expanded(
                  child: Text(
                    monthName(l, _month),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  key: const Key('month-next'),
                  tooltip: l.monthNext,
                  icon: const Icon(Icons.chevron_right),
                  onPressed: _month.isBefore(thisMonth) ? () => _go(1) : null,
                ),
              ],
            ),
          ),
          Expanded(
            child: load.when(
              skipLoadingOnRefresh: true,
              skipLoadingOnReload: true,
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => LoadError(
                onRetry: () {
                  ref.invalidate(kharchaMonthProvider(key));
                  ref.invalidate(kharchaReportProvider(key));
                },
              ),
              data: (r) => _body(context, r),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, MonthReport r) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final s = r.summary;
    Widget heading(String t) => Padding(
      padding: const EdgeInsets.only(top: Tokens.s5, bottom: Tokens.s2),
      child: Text(
        t,
        style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
      ),
    );

    return RefreshIndicator(
      onRefresh: () async =>
          ref.invalidate(kharchaReportProvider((widget.spaceId, _month))),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          Tokens.s4,
          0,
          Tokens.s4,
          Tokens.s7 * 2,
        ),
        children: [
          BudgetSummary(summary: s, showMonth: false),
          heading(l.kharchaSummary),
          if (r.rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Tokens.s4),
              child: Text(
                l.kharchaNothing,
                style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          for (final row in r.rows)
            BookRowTile(
              row: row,
              onTap: () => row.isHouse
                  ? _open(row.house!)
                  : context.push(
                      '/space/${widget.spaceId}/party/${row.party!.id}/entry/${row.id}',
                    ),
            ),
          if (s.byKind.isNotEmpty) ...[
            heading(l.kharchaByType),
            for (final k in s.byKind)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Tokens.s1),
                child: Row(
                  children: [
                    Expanded(child: Text(kindLabel(l, k.key))),
                    Text(
                      Money.format(k.value),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontFamily: 'Roboto',
                      ),
                    ),
                  ],
                ),
              ),
          ],
          heading(l.kharchaForOthers),
          if (r.people.isEmpty)
            Text(
              l.kharchaPeopleHint,
              style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          for (final p in r.people)
            Card(
              margin: const EdgeInsets.only(bottom: Tokens.s2),
              child: ExpansionTile(
                title: Text(
                  p.party.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  [
                    if (p.boughtPaisa > 0)
                      '${l.kharchaBoughtFor}: ${Money.format(p.boughtPaisa)}',
                    if (p.owesPaisa > 0)
                      '${l.kharchaToReceive}: ${Money.format(p.owesPaisa)}',
                  ].join(' · '),
                ),
                children: [
                  for (final e in p.bought)
                    ListTile(
                      dense: true,
                      title: Text(e.note ?? ''),
                      subtitle: Text(friendlyDate(context, e.entryDate)),
                      trailing: Text(
                        Money.format(e.amountPaisa),
                        style: const TextStyle(fontFamily: 'Roboto'),
                      ),
                    ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.person_outline),
                    title: Text(
                      p.owesPaisa >= 0 ? l.youWillGet : l.youWillGive,
                    ),
                    trailing: Text(
                      Money.format(p.owesPaisa.abs()),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontFamily: 'Roboto',
                      ),
                    ),
                    onTap: () => context.push(
                      '/space/${widget.spaceId}/party/${p.party.id}',
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _open(Kharcha k) async {
    final l = AppLocalizations.of(context);
    final me = ref.read(currentUserProvider).value?.id;
    final canChange = _manager || (k.createdBy == me && _canAdd) || me == null;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                k.item,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(
                [
                  longDate(ctx, k.date),
                  k.isIn ? l.kharchaMoneyIn : kindLabel(l, k.kind),
                  if (k.createdByName != null)
                    l.kharchaAddedBy(k.createdByName!),
                ].join('\n'),
              ),
              trailing: Text(
                'Rs ${Money.format(k.amountPaisa)}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontFamily: 'Roboto',
                ),
              ),
            ),
            if (k.hasReceipt)
              ListTile(
                key: const Key('receipt-view'),
                leading: const Icon(Icons.receipt_long_outlined),
                title: Text(l.receiptView),
                onTap: () => Navigator.pop(ctx, 'receipt'),
              ),
            if (canChange) ...[
              const Divider(),
              ListTile(
                key: const Key('receipt-attach-row'),
                leading: const Icon(Icons.attach_file),
                title: Text(k.hasReceipt ? l.receiptReplace : l.receiptAdd),
                onTap: () => Navigator.pop(ctx, 'attach'),
              ),
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: Text(l.kharchaEdit),
                onTap: () => Navigator.pop(ctx, 'edit'),
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Tokens.give),
                title: Text(
                  l.kharchaDelete,
                  style: const TextStyle(color: Tokens.give),
                ),
                onTap: () => Navigator.pop(ctx, 'delete'),
              ),
            ],
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'receipt') {
      await openReceipt(context, k);
      return;
    }
    if (action == 'attach') {
      final f = await pickReceipt(context);
      if (f == null || !mounted) return;
      try {
        await ref.read(kharchaRepositoryProvider).attachReceipt(k, f);
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(l.receiptAttached)));
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(l.errorGeneric)));
        }
      }
      return;
    }
    if (action == 'edit') {
      context.push('/space/${widget.spaceId}/kharcha/add', extra: k);
    } else if (action == 'delete') {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text(l.kharchaDeleteAsk),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l.no),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Tokens.give),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l.kharchaDelete),
            ),
          ],
        ),
      );
      if (yes != true || !mounted) return;
      try {
        await ref.read(kharchaRepositoryProvider).delete(k.id);
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(l.kharchaDeleted)));
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(l.errorGeneric)));
        }
      }
    }
  }

  Future<void> _share(bool pdf) async {
    final l = AppLocalizations.of(context);
    final report = ref
        .read(kharchaReportProvider((widget.spaceId, _month)))
        .value;
    if (report == null) return;
    final name = _space?.name ?? '';
    final rtl = Directionality.of(context) == TextDirection.rtl;
    setState(() => _sharing = true);
    try {
      if (pdf) {
        final bytes = await monthPdf(
          l: l,
          report: report,
          spaceName: name,
          rtl: rtl,
        );
        await Printing.sharePdf(
          bytes: bytes,
          filename: 'expenses-${monthKey(_month)}.pdf',
        );
      } else {
        await SharePlus.instance.share(
          ShareParams(text: monthMessage(l, report, name)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.errorGeneric)));
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }
}
