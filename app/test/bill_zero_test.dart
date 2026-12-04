// A bill whose items have no price comes to Rs 0. It cannot go on the
// customer's khata, so the screen says why and keeps the button off,
// instead of failing with a general error after the tap.
import 'package:duebook/features/invoices/bill_screen.dart';
import 'package:duebook/features/invoices/invoice_labels.dart';
import 'package:duebook/features/invoices/invoice_models.dart';
import 'package:duebook/features/invoices/invoices_repository.dart';
import 'package:duebook/features/jobs/jobs_models.dart';
import 'package:duebook/features/jobs/jobs_repository.dart';
import 'package:duebook/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/pump_app.dart';

void main() {
  testWidgets('a Rs 0 bill says to add prices and cannot be issued', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final holder = ValueNotifier<Widget>(const SizedBox.shrink());
    final c = await pumpScreen(
      tester,
      ValueListenableBuilder<Widget>(
        valueListenable: holder,
        builder: (_, w, _) => w,
      ),
    );
    late String jobId;
    await tester.runAsync(() async {
      final jobs = c.read(jobsRepositoryProvider) as PreviewJobsRepository;
      await jobs.ready;
      final job = (await jobs.jobs('b'))
          .firstWhere((j) => j.status == JobStatus.confirmed);
      jobId = job.id;
      await jobs.setStatus(jobId, JobStatus.working);
      await c.read(invoicesRepositoryProvider).setJobItems('b', jobId, [
        JobItem(
          id: '',
          jobId: jobId,
          description: 'Cat 6 90m',
          qty: 1,
          unitPricePaisa: 0,
        ),
      ]);
    });
    holder.value = BillScreen(spaceId: 'b', jobId: jobId);
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      if (find.text('Issue the bill').evaluate().isNotEmpty) break;
    }
    await tester.pump();

    expect(find.byKey(const Key('bill-zero-total')), findsOneWidget);
    expect(find.text('No price'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Issue the bill'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(button.onPressed, isNull);
  });

  test('the server refusing a Rs 0 bill gets the same plain message', () {
    final l = AppLocalizationsEn();
    expect(
      friendlyError(
        l,
        Exception(
          'new row for relation "entries" violates check constraint '
          '"entries_amount_paisa_check"',
        ),
      ),
      l.billZeroTotal,
    );
  });
}
