import 'package:flutter/material.dart';

import '../../core/theme/tokens.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../../l10n/app_localizations.dart';
import 'kharcha_labels.dart';
import 'month_report.dart';

/// One line of the family book: what, type, for whom, who added it, amount.
class BookRowTile extends StatelessWidget {
  const BookRowTile({super.key, required this.row, this.onTap});
  final BookRow row;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final color = row.isIn ? Tokens.get : Tokens.give;
    final kind = row.kind == null || row.kind!.trim().isEmpty
        ? null
        : kindLabel(l, row.kind);
    return Card(
      key: Key('book-row-${row.id}'),
      margin: const EdgeInsets.only(bottom: Tokens.s2),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          child: row.isHouse
              ? Icon(
                  row.isIn ? Icons.savings_outlined : Icons.home_outlined,
                  color: color,
                )
              : Text(
                  row.party!.initials,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontFamily: 'Roboto',
                  ),
                ),
        ),
        title: Text(
          row.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text.rich(
          TextSpan(
            children: [
              if (row.hasReceipt)
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(end: 4),
                    child: Icon(
                      Icons.receipt_long,
                      key: Key('has-receipt-${row.id}'),
                      size: 16,
                      color: scheme.primary,
                    ),
                  ),
                ),
              TextSpan(
                text: [
                  friendlyDate(context, row.date),
                  row.isHouse ? l.bookHouse : row.party!.name,
                  ?kind,
                  if (row.createdByName != null) row.createdByName!,
                ].join(' · '),
              ),
            ],
          ),
        ),
        trailing: Text(
          '${row.isIn ? '+' : '-'}${Money.format(row.amountPaisa)}',
          style: text.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: color,
            fontFamily: 'Roboto',
          ),
        ),
      ),
    );
  }
}
