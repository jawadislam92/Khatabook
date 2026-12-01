import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/tokens.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/load_error.dart';
import '../../l10n/app_localizations.dart';
import 'kharcha_labels.dart';
import 'kharcha_models.dart';
import 'kharcha_repository.dart';

/// This month's kharcha on the family group home: budget, spent, left, and
/// the two actions. Shows nothing while the book is off.
class BudgetCard extends ConsumerWidget {
  const BudgetCard({super.key, required this.spaceId, this.canAdd = true});
  final String spaceId;
  final bool canAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = monthOf(DateTime.now());
    final load = ref.watch(kharchaMonthProvider((spaceId, month)));
    if (load.failed) {
      return LoadError(
        onRetry: () => ref.invalidate(kharchaMonthProvider((spaceId, month))),
      );
    }
    final s = load.value;
    if (s == null || s.budgetPaisa == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: Tokens.s3),
      child: BudgetSummary(
        summary: s,
        onTap: () => context.push('/space/$spaceId/kharcha'),
        actions: canAdd
            ? Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('add-kharcha'),
                      style: FilledButton.styleFrom(
                        backgroundColor: Tokens.give,
                        minimumSize: const Size.fromHeight(52),
                      ),
                      onPressed: () =>
                          context.push('/space/$spaceId/kharcha/add'),
                      icon: const Icon(Icons.shopping_bag_outlined),
                      label: Text(AppLocalizations.of(context).addKharcha),
                    ),
                  ),
                  const SizedBox(width: Tokens.s3),
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('paisa-aaya'),
                      style: FilledButton.styleFrom(
                        backgroundColor: Tokens.get,
                        minimumSize: const Size.fromHeight(52),
                      ),
                      onPressed: () =>
                          context.push('/space/$spaceId/kharcha/add?dir=in'),
                      icon: const Icon(Icons.savings_outlined),
                      label: Text(AppLocalizations.of(context).paisaAaya),
                    ),
                  ),
                ],
              )
            : null,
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
  });
  final MonthSummary summary;
  final bool showMonth;
  final VoidCallback? onTap;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final s = summary;
    final barColor = s.over
        ? Tokens.give
        : (s.used > 0.85 ? Tokens.saffronDeep : Tokens.get);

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
                  Money.format(paisa),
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
              if (s.budgetPaisa == null)
                Text(l.kharchaNoBudget, style: text.bodyMedium)
              else
                Row(
                  children: [
                    figure(l.kharchaBudget, s.budgetPaisa!),
                    if (s.inPaisa > 0)
                      figure(l.kharchaMoneyIn, s.inPaisa, color: Tokens.get),
                    figure(l.kharchaSpent, s.spentPaisa),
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
