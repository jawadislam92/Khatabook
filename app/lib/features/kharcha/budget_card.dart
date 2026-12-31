import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/tokens.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/load_error.dart';
import '../../l10n/app_localizations.dart';
import '../ledger/ledger_models.dart';
import 'book_row_tile.dart';
import 'kharcha_labels.dart';
import 'kharcha_models.dart';
import 'kharcha_repository.dart';
import 'month_report.dart';

/// The top of a family book: one card with this month's money (budget,
/// spent, left, money in) and the people totals (you will get / give), the
/// two actions Money out and Money in, and the latest records of the month.
class FamilyBookHeader extends ConsumerWidget {
  const FamilyBookHeader({
    super.key,
    required this.spaceId,
    required this.totals,
    this.canAdd = true,
    this.manager = false,
    this.onPeopleTap,
    this.tour,
    this.onLoaded,
  });

  /// Called after the card has loaded and been drawn.
  final VoidCallback? onLoaded;
  final String spaceId;
  final SpaceTotals totals;
  final bool canAdd;
  final bool manager;

  /// Opens the people list when "You will get / give" is tapped.
  final VoidCallback? onPeopleTap;

  /// Anchors the first-run tour points at, in this order: card, money
  /// buttons, people buttons, this month.
  final List<GlobalKey>? tour;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final month = monthOf(DateTime.now());
    final key = (spaceId, month);
    final load = ref.watch(kharchaReportProvider(key));
    void retry() {
      ref.invalidate(kharchaMonthProvider(key));
      ref.invalidate(kharchaReportProvider(key));
    }

    final buttons = canAdd
        ? Column(
            children: [
              Padding(
                key: tour?[1],
                padding: const EdgeInsets.only(top: Tokens.s3),
                child: Row(
                  children: [
                    Expanded(
                      child: _BigButton(
                        key: const Key('money-out'),
                        label: l.moneyOut,
                        icon: Icons.north_east_rounded,
                        color: Tokens.give,
                        onTap: () =>
                            context.push('/space/$spaceId/add?dir=out'),
                      ),
                    ),
                    const SizedBox(width: Tokens.s3),
                    Expanded(
                      child: _BigButton(
                        key: const Key('money-in'),
                        label: l.kharchaMoneyIn,
                        icon: Icons.south_west_rounded,
                        color: Tokens.get,
                        onTap: () => context.push('/space/$spaceId/add?dir=in'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Tokens.s4),
              _UdhaarCard(
                key: tour?[2],
                spaceId: spaceId,
                totals: totals,
                onPeopleTap: onPeopleTap,
              ),
            ],
          )
        : Padding(
            padding: const EdgeInsets.only(top: Tokens.s4),
            child: _UdhaarCard(
              spaceId: spaceId,
              totals: totals,
              onPeopleTap: onPeopleTap,
              canAdd: false,
            ),
          );

    return load.when(
      loading: () => Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(Tokens.s5),
            child: Center(child: CircularProgressIndicator()),
          ),
          buttons,
        ],
      ),
      error: (_, _) => Column(
        children: [
          LoadError(onRetry: retry),
          buttons,
        ],
      ),
      data: (r) {
        if (onLoaded != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) => onLoaded!());
        }
        final recent = r.rows.take(5).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BudgetSummary(
              key: tour?[0],
              summary: r.summary,
              onTap: () => context.push('/space/$spaceId/kharcha'),
              onSetBudget: manager
                  ? () => context.push('/space/$spaceId/kharcha/settings')
                  : null,
            ),
            buttons,
            const SizedBox(height: Tokens.s5),
            Row(
              key: tour?[3],
              children: [
                Expanded(
                  child: Text(
                    l.thisMonth,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (r.rows.isNotEmpty)
                  TextButton(
                    key: const Key('book-see-all'),
                    onPressed: () => context.push('/space/$spaceId/kharcha'),
                    child: Text(l.bookSeeAll),
                  ),
              ],
            ),
            const SizedBox(height: Tokens.s2),
            if (recent.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: Tokens.s3),
                child: Text(
                  l.kharchaNothing,
                  style: text.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            for (final row in recent)
              BookRowTile(
                row: row,
                onTap: () => context.push(
                  row.isHouse
                      ? '/space/$spaceId/kharcha'
                      : '/space/$spaceId/party/${row.party!.id}/entry/${row.id}',
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Money with people, all time: what you will get and give, and the two
/// person buttons. Kept apart from the month because it is not monthly.
class _UdhaarCard extends StatelessWidget {
  const _UdhaarCard({
    super.key,
    required this.spaceId,
    required this.totals,
    this.onPeopleTap,
    this.canAdd = true,
  });
  final String spaceId;
  final SpaceTotals totals;
  final VoidCallback? onPeopleTap;
  final bool canAdd;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    Widget figure(String label, int paisa, Color color, Key key) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: text.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              'Rs ${Money.format(paisa)}',
              key: key,
              style: text.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: color,
                fontFamily: 'Roboto',
              ),
            ),
          ),
        ],
      ),
    );
    return Card(
      key: const Key('udhaar-card'),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Tokens.radius),
        side: BorderSide(color: scheme.outline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Tokens.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.udhaarAllTime,
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: Tokens.s2),
            InkWell(
              key: const Key('book-people-totals'),
              onTap: onPeopleTap,
              child: Row(
                children: [
                  figure(
                    l.youWillGet,
                    totals.willGetPaisa,
                    Tokens.get,
                    const Key('book-will-get'),
                  ),
                  figure(
                    l.youWillGive,
                    totals.willGivePaisa,
                    Tokens.give,
                    const Key('book-will-give'),
                  ),
                  if (onPeopleTap != null) const Icon(Icons.chevron_right),
                ],
              ),
            ),
            if (canAdd) ...[
              const SizedBox(height: Tokens.s3),
              _PersonButton(
                key: const Key('person-gave'),
                label: l.gaveToSomeone,
                icon: Icons.north_east_rounded,
                color: Tokens.give,
                onTap: () =>
                    context.push('/space/$spaceId/add?dir=out&person=1'),
              ),
              const SizedBox(height: Tokens.s2),
              _PersonButton(
                key: const Key('person-took'),
                label: l.tookFromSomeone,
                icon: Icons.south_west_rounded,
                color: Tokens.get,
                onTap: () =>
                    context.push('/space/$spaceId/add?dir=in&person=1'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final simple = MediaQuery.textScalerOf(context).scale(1) > 1.2;
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        minimumSize: Size(double.infinity, simple ? 72 : 60),
        padding: const EdgeInsets.symmetric(
          horizontal: Tokens.s3,
          vertical: Tokens.s3,
        ),
      ),
      onPressed: onTap,
      icon: Icon(icon, size: 26),
      label: Text(label, textAlign: TextAlign.center),
    );
  }
}

class _PersonButton extends StatelessWidget {
  const _PersonButton({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withValues(alpha: 0.6), width: 1.5),
        minimumSize: const Size.fromHeight(52),
        padding: const EdgeInsets.symmetric(horizontal: Tokens.s3),
        alignment: AlignmentDirectional.centerStart,
      ),
      onPressed: onTap,
      child: Row(
        children: [
          const Icon(Icons.person_outline, size: 22),
          const SizedBox(width: Tokens.s1),
          Icon(icon, size: 18),
          const SizedBox(width: Tokens.s3),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}

/// The budget numbers and bar, used on the card and at the top of the month.
class BudgetSummary extends StatelessWidget {
  const BudgetSummary({
    super.key,
    required this.summary,
    this.onTap,
    this.actions,
    this.showMonth = true,
    this.onSetBudget,
  });

  final MonthSummary summary;
  final bool showMonth;
  final VoidCallback? onTap;
  final Widget? actions;

  /// Shown as "Set a budget" when no budget is set.
  final VoidCallback? onSetBudget;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final s = summary;
    // Green, then amber from 75%, red from 100%.
    final pct = s.usedPercent ?? 0;
    final barColor = pct >= 100
        ? Tokens.give
        : (pct >= 75 ? Tokens.saffronDeep : Tokens.get);

    Widget figure(String label, int paisa, {Color? color, Key? key}) =>
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: text.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  'Rs ${Money.format(paisa)}',
                  key: key,
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: color,
                    fontFamily: 'Roboto',
                  ),
                ),
              ),
            ],
          ),
        );

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Tokens.radius),
        side: BorderSide(color: Tokens.familyHue.withValues(alpha: 0.5)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(Tokens.radius),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(Tokens.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showMonth) ...[
                Row(
                  children: [
                    const Icon(
                      Icons.account_balance_wallet_outlined,
                      color: Tokens.familyHue,
                    ),
                    const SizedBox(width: Tokens.s2),
                    Expanded(
                      child: Text(
                        monthName(l, s.month),
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (onTap != null) const Icon(Icons.chevron_right),
                  ],
                ),
                const SizedBox(height: Tokens.s3),
              ],
              if (s.budgetPaisa == null) ...[
                Row(
                  children: [
                    figure(l.kharchaSpent, s.spentPaisa, color: Tokens.give),
                    figure(l.kharchaMoneyIn, s.inPaisa, color: Tokens.get),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l.kharchaNoBudget,
                        style: text.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (onSetBudget != null)
                      TextButton(
                        key: const Key('set-budget'),
                        onPressed: onSetBudget,
                        child: Text(l.bookSetBudget),
                      ),
                  ],
                ),
              ] else
                Row(
                  children: [
                    figure(l.kharchaBudget, s.budgetPaisa!),
                    figure(l.kharchaSpent, s.spentPaisa, color: Tokens.give),
                    figure(
                      s.over ? l.kharchaOver : l.kharchaLeft,
                      s.leftPaisa.abs(),
                      color: s.over ? Tokens.give : Tokens.get,
                      key: const Key('kharcha-left'),
                    ),
                  ],
                ),
              if (s.budgetPaisa != null) ...[
                const SizedBox(height: Tokens.s3),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: s.used,
                    minHeight: 10,
                    color: barColor,
                    backgroundColor: barColor.withValues(alpha: 0.15),
                  ),
                ),
                const SizedBox(height: Tokens.s1),
                Text(
                  l.budgetUsed('$pct'),
                  key: const Key('budget-used'),
                  style: text.bodyMedium?.copyWith(
                    color: pct >= 75 ? barColor : scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                // Money in stays on its own line; it does not raise the limit.
                if (s.inPaisa > 0) ...[
                  const SizedBox(height: Tokens.s3),
                  Row(
                    children: [
                      figure(
                        l.kharchaMoneyIn,
                        s.inPaisa,
                        color: Tokens.get,
                        key: const Key('kharcha-in'),
                      ),
                    ],
                  ),
                ],
              ],
              if (actions != null) ...[
                const SizedBox(height: Tokens.s4),
                actions!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
