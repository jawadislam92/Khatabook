// Monthly kharcha book in a family group: budget card, adding for the house
// or for a person, money in, months, the summary and the report.
import 'package:duebook/core/widgets/number_pad.dart';
import 'package:duebook/features/kharcha/add_kharcha_screen.dart';
import 'package:duebook/features/kharcha/budget_settings_screen.dart';
import 'package:duebook/features/kharcha/kharcha_models.dart';
import 'package:duebook/features/kharcha/kharcha_repository.dart';
import 'package:duebook/features/kharcha/month_report.dart';
import 'package:duebook/features/kharcha/month_screen.dart';
import 'package:duebook/features/ledger/ledger_models.dart';
import 'package:duebook/features/ledger/ledger_repository.dart';
import 'package:duebook/features/ledger/space_home_screen.dart';
import 'package:duebook/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'helpers/pump_app.dart';

// Preview family group 'f': budget 1,00,000; spent 3,200 + 9,000 + 14,500 +
// 2,400 = 29,100; money in 5,000. Left 75,900.
const _left = '75,900';

class _Failing extends PreviewKharchaRepository {
  bool fail = true;
  @override
  Future<List<Kharcha>> month(String spaceId, DateTime month) =>
      fail ? Future.error(Exception('offline')) : super.month(spaceId, month);
}

void _phone(WidgetTester tester, {Size size = const Size(1080, 2340)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = size.width > 800 ? 3 : 2;
  addTearDown(tester.view.reset);
}

GoRouter _router(String space) {
  final r = GoRouter(
    initialLocation: '/space/$space',
    routes: [
      GoRoute(
        path: '/space/:sid',
        builder: (_, st) => SpaceHomeScreen(spaceId: st.pathParameters['sid']!),
        routes: [
          GoRoute(
            path: 'kharcha',
            builder: (_, st) =>
                KharchaMonthScreen(spaceId: st.pathParameters['sid']!),
            routes: [
              GoRoute(
                path: 'add',
                builder: (_, st) => AddKharchaScreen(
                  spaceId: st.pathParameters['sid']!,
                  isIn: st.uri.queryParameters['dir'] == 'in',
                  existing: st.extra is Kharcha ? st.extra! as Kharcha : null,
                ),
              ),
              GoRoute(
                path: 'settings',
                builder: (_, st) =>
                    BudgetSettingsScreen(spaceId: st.pathParameters['sid']!),
              ),
            ],
          ),
          GoRoute(
            path: 'party/:pid',
            builder: (_, _) => const Text('party page'),
          ),
        ],
      ),
    ],
  );
  addTearDown(r.dispose);
  return r;
}

Future<ProviderContainer> _home(
  WidgetTester tester, {
  String space = 'f',
  KharchaRepository? repo,
}) async {
  _phone(tester);
  return pumpScreen(
    tester,
    Router.withConfig(config: _router(space)),
    overrides: [
      if (repo != null) kharchaRepositoryProvider.overrideWithValue(repo),
    ],
  );
}

Future<void> _type(WidgetTester tester, String digits) async {
  for (final d in digits.split('')) {
    await tester.tap(find.widgetWithText(InkWell, d).last);
    await tester.pump();
  }
}

Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('kharcha-save')));
  await tester.tap(find.byKey(const Key('kharcha-save')));
  await tester.pumpAndSettle();
}

Future<void> _show(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(
    f,
    100,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

String _leftText(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('kharcha-left')).first).data!;

void main() {
  test('the month adds up', () {
    final now = DateTime(2026, 12, 5);
    Kharcha k(
      int rupees,
      String? kind, {
      bool isIn = false,
      bool gone = false,
    }) => Kharcha(
      id: '$rupees$kind',
      spaceId: 'f',
      isIn: isIn,
      amountPaisa: rupees * 100,
      date: now,
      item: 'x',
      kind: kind,
      createdBy: 'u',
      createdAt: now,
      voidedAt: gone ? now : null,
    );
    final s = MonthSummary(
      month: DateTime(2026, 12),
      budgetPaisa: 10000000,
      rows: [
        k(3000, 'grocery'),
        k(2000, 'grocery'),
        k(500, null),
        k(700, 'Guests'),
        k(4000, 'bills', gone: true),
        k(1000, null, isIn: true),
      ],
    );
    expect(s.spentPaisa, 620000);
    expect(s.inPaisa, 100000);
    expect(s.leftPaisa, 10000000 + 100000 - 620000);
    expect(s.over, isFalse);
    expect(s.byKind.map((e) => (e.key, e.value)).toList(), [
      ('grocery', 500000),
      ('Guests', 70000),
      ('other', 50000),
    ]);
    final over = MonthSummary(
      month: DateTime(2026, 12),
      budgetPaisa: 100000,
      rows: [k(2000, 'grocery')],
    );
    expect(over.over, isTrue);
    expect(over.used, 1);
    expect(parseMonthKey(monthKey(DateTime(2026, 1, 9))), DateTime(2026));
    expect(parseMonthKey('2026-13'), isNull);
  });

  test('people part: bought this month and what they owe', () {
    final party = const Party(id: 'a', spaceId: 'f', name: 'Awais');
    Entry e(EntryDirection d, int rupees, {bool voided = false}) => Entry(
      id: '$d$rupees',
      spaceId: 'f',
      bookId: 'b',
      partyId: 'a',
      direction: d,
      amountPaisa: rupees * 100,
      entryDate: DateTime(2026, 12, 3),
      note: 'Shoes',
      createdBy: 'u',
      createdAt: DateTime(2026, 12, 3),
      voidedAt: voided ? DateTime(2026, 12, 4) : null,
    );
    final people = peopleForMonth(
      [
        e(EntryDirection.gave, 3000),
        e(EntryDirection.gave, 999, voided: true),
        e(EntryDirection.got, 1000),
      ],
      [
        PartyBalance(party: party, balancePaisa: 450000, entryCount: 3),
        const PartyBalance(
          party: Party(id: 'z', spaceId: 'f', name: 'Settled'),
          balancePaisa: 0,
          entryCount: 0,
        ),
      ],
    );
    expect(people, hasLength(1));
    expect(people.single.boughtPaisa, 300000);
    expect(people.single.paidBackPaisa, 100000);
    expect(people.single.owesPaisa, 450000);
  });

  testWidgets('kharcha for the house lowers what is left', (tester) async {
    await _home(tester);
    expect(_leftText(tester), _left);
    await tester.tap(find.byKey(const Key('add-kharcha')));
    await tester.pumpAndSettle();
    await _type(tester, '1000');
    await tester.enterText(find.byKey(const Key('kharcha-item')), 'Atta');
    await _show(tester, find.text('Grocery'));
    await tester.tap(find.text('Grocery'));
    await _save(tester);
    expect(find.byKey(const Key('add-kharcha')), findsOneWidget);
    expect(_leftText(tester), '74,900');
  });

  testWidgets('kharcha for a person goes on their page, not the budget', (
    tester,
  ) async {
    final c = await _home(tester);
    await tester.tap(find.byKey(const Key('add-kharcha')));
    await tester.pumpAndSettle();
    await _show(tester, find.widgetWithText(ChoiceChip, 'Ahmed Mamu'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Ahmed Mamu'));
    await tester.pumpAndSettle();
    await _show(tester, find.textContaining('Not from the budget'));
    expect(find.textContaining('Not from the budget'), findsOneWidget);
    expect(find.text('Type'), findsNothing);
    await _type(tester, '500');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 600));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('kharcha-item')), 'Shirt');
    await _save(tester);
    expect(_leftText(tester), _left);
    final ahmed =
        (await c.read(ledgerRepositoryProvider).partiesWithBalances('f'))
            .firstWhere((p) => p.party.name == 'Ahmed Mamu');
    final entries = await c
        .read(ledgerRepositoryProvider)
        .entriesForParty(ahmed.party.id);
    final shirt = entries.firstWhere((e) => e.note == 'Shirt');
    expect(shirt.direction, EntryDirection.gave);
    expect(shirt.amountPaisa, 50000);
  });

  testWidgets('the number pad steps aside while the keyboard is up', (
    tester,
  ) async {
    await _home(tester);
    await tester.tap(find.byKey(const Key('add-kharcha')));
    await tester.pumpAndSettle();
    expect(find.byType(NumberPad), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(find.byType(NumberPad), findsNothing);
    expect(find.byKey(const Key('kharcha-item')).hitTestable(), findsOneWidget);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(find.byType(NumberPad), findsOneWidget);
  });

  testWidgets('an item is needed', (tester) async {
    await _home(tester);
    await tester.tap(find.byKey(const Key('add-kharcha')));
    await tester.pumpAndSettle();
    await _type(tester, '200');
    await _save(tester);
    expect(find.text('Write what it was'), findsOneWidget);
  });

  testWidgets('paisa aaya for the house raises what is left', (tester) async {
    await _home(tester);
    await tester.tap(find.byKey(const Key('paisa-aaya')));
    await tester.pumpAndSettle();
    expect(find.text('Type'), findsNothing);
    await _type(tester, '2000');
    await tester.enterText(find.byKey(const Key('kharcha-item')), 'From Abbu');
    await _save(tester);
    expect(_leftText(tester), '77,900');
  });

  testWidgets('over the budget shows in red', (tester) async {
    final repo = PreviewKharchaRepository();
    await repo.setBudget('f', 1000000);
    await _home(tester, repo: repo);
    expect(find.text('Over budget'), findsOneWidget);
    expect(_leftText(tester), '14,100');
    final style = tester.widget<Text>(find.byKey(const Key('kharcha-left')));
    expect(style.style?.color, const Color(0xFFDC2626));
  });

  testWidgets('no budget, no card; a business group never has one', (
    tester,
  ) async {
    await _home(tester, space: 'p');
    expect(find.byKey(const Key('add-kharcha')), findsNothing);
    await _home(tester, space: 'b');
    expect(find.byKey(const Key('add-kharcha')), findsNothing);
  });

  testWidgets('the owner sets the budget from the menu', (tester) async {
    await _home(tester, space: 'p');
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Monthly kharcha book'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Each month starts again'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('budget-amount')), '80000');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('budget-save')));
    await tester.pumpAndSettle();
    expect(_leftText(tester), '80,000');
  });

  testWidgets('the month screen: rows, types, people, other months', (
    tester,
  ) async {
    await _home(tester);
    await tester.tap(find.text('Spent'));
    await tester.pumpAndSettle();
    expect(find.text('Electricity bill'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Spent by type'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Bills'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Rafiq Tailor'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.byKey(const Key('month-back')));
    await tester.pumpAndSettle();
    expect(find.text('Nothing written for this month yet.'), findsOneWidget);
    expect(find.text('1,00,000'), findsWidgets);
    await tester.tap(find.byKey(const Key('month-back')));
    await tester.pumpAndSettle();
    expect(find.text('No budget set for this month'), findsOneWidget);
  });

  testWidgets('a row can be deleted', (tester) async {
    await _home(tester);
    await tester.tap(find.text('Spent'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Electricity bill'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Electricity bill'), findsNothing);
    expect(_leftText(tester), '90,400');
  });

  testWidgets('a failed load shows the error with a retry', (tester) async {
    final repo = _Failing();
    _phone(tester);
    await pumpScreen(
      tester,
      const KharchaMonthScreen(spaceId: 'f'),
      overrides: [kharchaRepositoryProvider.overrideWithValue(repo)],
    );
    expect(find.text('Try again'), findsOneWidget);
    repo.fail = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Electricity bill'), findsOneWidget);
  });

  testWidgets('fits in Urdu on a small phone', (tester) async {
    _phone(tester, size: const Size(720, 1280));
    final r = _router('f');
    await pumpScreen(
      tester,
      Router.withConfig(config: r),
      language: 'ur',
      simpleMode: true,
    );
    expect(tester.takeException(), isNull);
    for (final path in ['/space/f/kharcha/add', '/space/f/kharcha']) {
      r.go(path);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  test('the report builds in English and Urdu', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final repo = PreviewKharchaRepository();
    final m = monthOf(DateTime.now());
    final report = MonthReport(
      summary: MonthSummary(
        month: m,
        budgetPaisa: await repo.budget('f', m),
        rows: await repo.month('f', m),
      ),
      people: [
        PersonMonth(
          party: const Party(id: 'r', spaceId: 'f', name: 'Rafiq Tailor'),
          bought: [
            Entry(
              id: 'e',
              spaceId: 'f',
              bookId: 'b',
              partyId: 'r',
              direction: EntryDirection.gave,
              amountPaisa: 350000,
              entryDate: m,
              note: 'Eid clothes',
              createdBy: 'u',
              createdAt: m,
            ),
          ],
          paidBackPaisa: 0,
          owesPaisa: 350000,
        ),
      ],
    );
    for (final lang in ['en', 'ur']) {
      final l = lookupAppLocalizations(Locale(lang));
      final msg = monthMessage(l, report, 'Family');
      expect(msg, contains('29,100'));
      expect(msg, contains('Rafiq Tailor'));
      if (lang == 'en') expect(msg, contains('Total spent: Rs 29,100'));
      final bytes = await monthPdf(
        l: l,
        report: report,
        spaceName: 'Family',
        rtl: lang == 'ur',
      );
      expect(bytes.length, greaterThan(1000));
    }
  });
}
