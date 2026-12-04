// The bell on the Books screen opens the alerts list and shows how many are
// new, so alerts are easy to find after the phone notification is gone.
import 'package:duebook/features/jobs/alerts_bell.dart';
import 'package:duebook/features/jobs/jobs_repository.dart';
import 'package:duebook/features/spaces/spaces_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/pump_app.dart';

void main() {
  testWidgets('the Books screen has the bell with the count of new alerts', (
    tester,
  ) async {
    final c = await pumpScreen(tester, const SpacesScreen());
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    expect(find.byType(AlertsBell), findsOneWidget);
    final unread = (await tester.runAsync(
      () => c.read(notificationsProvider.future),
    ))!.where((n) => n.unread).length;
    expect(unread, greaterThan(0));
    final badge = tester.widget<Badge>(
      find.descendant(
        of: find.byType(AlertsBell),
        matching: find.byType(Badge),
      ),
    );
    expect(badge.isLabelVisible, isTrue);
    expect(find.text('$unread'), findsOneWidget);
  });
}
