import 'package:duebook/features/groups/activity_screen.dart';
import 'package:duebook/features/groups/groups_models.dart';
import 'package:duebook/features/groups/groups_repository.dart';
import 'package:duebook/features/ledger/ledger_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/pump_app.dart';

void main() {
  testWidgets('a row for a removed person does not open a page', (t) async {
    final at = DateTime(2026, 12, 7, 11);
    await pumpScreen(
      t,
      const ActivityScreen(spaceId: 'b'),
      overrides: [
        activityProvider('b').overrideWith(
          (_) async => [
            ActivityItem(
              at: at,
              kind: ActivityKind.entryAdded,
              actorId: 'u',
              actorName: 'Ali',
              partyName: 'Gone Person',
              partyId: 'removed',
              amountPaisa: 12300,
              direction: 'gave',
              entryId: 'e',
            ),
          ],
        ),
        partyBalancesProvider('b').overrideWith((_) async => const []),
      ],
    );
    await t.pumpAndSettle();
    final tile = t.widget<ListTile>(find.byType(ListTile));
    expect(tile.onTap, isNull);
  });
}
