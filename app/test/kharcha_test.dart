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
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:duebook/features/kharcha/voice_parser.dart';
import 'package:duebook/features/kharcha/voice_review_screen.dart';
import 'package:duebook/core/settings/app_settings.dart';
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
            path: 'add',
            builder: (_, st) => AddKharchaScreen(
              spaceId: st.pathParameters['sid']!,
              isIn: st.uri.queryParameters['dir'] == 'in',
              partyId: st.uri.queryParameters['party'],
              personOnly: st.uri.queryParameters['person'] == '1',
            ),
          ),
          GoRoute(
            path: 'party/:pid/entry/:eid',
            builder: (_, _) => const Text('entry page'),
          ),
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
  bool tourDone = true,
}) async {
  _phone(tester);
  return pumpScreen(
    tester,
    Router.withConfig(config: _router(space)),
    prefs: {'home_tour_done': tourDone},
    overrides: [
      if (repo != null) kharchaRepositoryProvider.overrideWithValue(repo),
    ],
  );
}

Future<void> _type(WidgetTester tester, String digits) async {
  // The pad opens from the amount box, like a keyboard.
  if (find.byType(NumberPad).evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      find.byKey(const Key('amount-box')),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('amount-box')));
    await tester.pumpAndSettle();
  }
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
  testWidgets('a spoken transfer requires explicit person selection', (
    tester,
  ) async {
    await _home(tester);
    for (final key in ['money-out', 'kharcha-voice']) {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }
    await tester.enterText(
      find.byKey(const Key('voice-text')),
      'I have given 2000 rupees to Awais Islam',
    );
    for (final action in ['Parse', 'Review']) {
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }
    FilledButton save() =>
        tester.widget(find.byKey(const Key('voice-save-all')));
    // Never guessed from the name that was heard.
    expect(find.textContaining('Pick the person'), findsOneWidget);
    expect(save().onPressed, isNull);
    await tester.tap(find.byKey(const Key('voice-card-0')));
    await tester.pumpAndSettle();
    expect(find.text('Home (budget)'), findsNothing);
    expect(find.text('Write what it was'), findsNothing);
    final person = find.widgetWithText(ChoiceChip, 'Ahmed Mamu');
    await tester.ensureVisible(person);
    await tester.tap(person);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('draft-done')));
    await tester.tap(find.byKey(const Key('draft-done')));
    await tester.pumpAndSettle();
    expect(save().onPressed, isNotNull);
  });
  testWidgets(
    'speech is English online, adds each turn, and cancel discards it',
    (tester) async {
      const channel = MethodChannel('rozbook/speech');
      final messenger = tester.binding.defaultBinaryMessenger;
      final requests = <MethodCall>[];
      final heard = ['500 milk today', '200 tea'];
      messenger.setMockMethodCallHandler(channel, (call) async {
        requests.add(call);
        return heard[requests.length - 1];
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await _home(tester);
      await tester.tap(find.byKey(const Key('money-out')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('kharcha-voice')));
      await tester.pumpAndSettle();
      expect(find.text('اردو'), findsNothing);
      await tester.tap(find.byKey(const Key('voice-speak')));
      await tester.pumpAndSettle();
      expect(requests.single.arguments, {
        'locale': 'en-US',
        'offline': false,
        'hold': true,
      });
      await tester.tap(find.byKey(const Key('voice-speak')));
      await tester.pumpAndSettle();
      // The second turn is added, not swapped in.
      expect(find.text('milk'), findsOneWidget);
      expect(find.text('tea'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('kharcha-save')))
            .onPressed,
        isNull,
      );
    },
  );
  testWidgets('voice entries show in one list and Save all saves them', (
    tester,
  ) async {
    await _home(tester);
    await tester.tap(find.byKey(const Key('money-out')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('kharcha-voice')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('voice-text')),
      '500 milk and 200 tea',
    );
    await tester.tap(find.text('Parse'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(find.text('milk'), findsOneWidget);
    expect(find.text('tea'), findsOneWidget);
    // Change the tea to 250 before saving.
    await tester.ensureVisible(find.byKey(const Key('voice-card-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('voice-card-1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('draft-amount')), '250');
    await tester.ensureVisible(find.byKey(const Key('draft-done')));
    await tester.tap(find.byKey(const Key('draft-done')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('voice-save-all')));
    await tester.pumpAndSettle();
    expect(_leftText(tester), '75,150');
  });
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
    await tester.tap(find.byKey(const Key('money-out')));
    await tester.pumpAndSettle();
    await _type(tester, '1000');
    await tester.enterText(find.byKey(const Key('kharcha-item')), 'Atta');
    await _show(tester, find.text('Grocery'));
    await tester.tap(find.text('Grocery'));
    await _save(tester);
    expect(find.byKey(const Key('money-out')), findsOneWidget);
    expect(_leftText(tester), '74,900');
  });

  testWidgets('I gave money to someone never asks what you bought', (
    tester,
  ) async {
    await _home(tester);
    final gave = find.byKey(const Key('person-gave'));
    await tester.ensureVisible(gave);
    await tester.tap(gave);
    await tester.pumpAndSettle();
    expect(find.text('What did you buy?'), findsNothing);
    expect(find.text('What was it for? (optional)'), findsOneWidget);
  });

  testWidgets('kharcha for a person goes on their page, not the budget', (
    tester,
  ) async {
    final c = await _home(tester);
    await tester.tap(find.byKey(const Key('money-out')));
    await tester.pumpAndSettle();
    await _show(tester, find.widgetWithText(ChoiceChip, 'Ahmed Mamu'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Ahmed Mamu'));
    await tester.pumpAndSettle();
    await _show(tester, find.textContaining('Not from the budget'));
    expect(find.textContaining('Not from the budget'), findsOneWidget);
    await _type(tester, '500');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 600));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('kharcha-item')), 'Shirt');
    await _save(tester);
    expect(_leftText(tester), _left);
    // The one card shows the people totals; Ahmed was owed 15,000.
    expect(
      tester.widget<Text>(find.byKey(const Key('book-will-give'))).data,
      '14,500',
    );
    // The new person entry shows under This month next to house rows.
    expect(find.text('Shirt'), findsOneWidget);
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

  testWidgets(
    'I got money from someone needs a person and adds to what I owe',
    (tester) async {
      await _home(tester);
      await _show(tester, find.byKey(const Key('person-took')));
      await tester.tap(find.byKey(const Key('person-took')));
      await tester.pumpAndSettle();
      expect(find.text('I got money from someone'), findsOneWidget);
      expect(find.byKey(const Key('for-home')), findsNothing);
      await _show(tester, find.byKey(const Key('pick-person')));
      expect(find.byKey(const Key('pick-person')), findsOneWidget);
      await _type(tester, '500');
      FilledButton save() =>
          tester.widget<FilledButton>(find.byKey(const Key('kharcha-save')));
      expect(save().onPressed, isNull);
      await _show(tester, find.widgetWithText(ChoiceChip, 'Ahmed Mamu'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Ahmed Mamu'));
      await tester.pumpAndSettle();
      expect(save().onPressed, isNotNull);
      await _save(tester);
      expect(_leftText(tester), _left);
      expect(
        tester.widget<Text>(find.byKey(const Key('book-will-give'))).data,
        '15,500',
      );
    },
  );

  testWidgets('business voice entries each need a person or customer', (
    tester,
  ) async {
    _phone(tester);
    final r = parseVoiceAll('500 petrol', now: DateTime.now());
    await pumpScreen(
      tester,
      VoiceReviewScreen(spaceId: 'b', entries: r.entries, business: true),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Pick the person or remove it'), findsOneWidget);
    FilledButton save() =>
        tester.widget<FilledButton>(find.byKey(const Key('voice-save-all')));
    expect(save().onPressed, isNull);
    await tester.tap(find.byKey(const Key('voice-card-0')));
    await tester.pumpAndSettle();
    expect(find.text('Home (budget)'), findsNothing);
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Khan Traders'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Khan Traders'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('draft-done')));
    await tester.tap(find.byKey(const Key('draft-done')));
    await tester.pumpAndSettle();
    expect(save().onPressed, isNotNull);
  });

  testWidgets('the first visit shows a short tour once', (tester) async {
    final c = await _home(tester, tourDone: false);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tour-card')), findsOneWidget);
    expect(find.textContaining('This card shows the month'), findsOneWidget);
    var steps = 0;
    while (find.byKey(const Key('tour-card')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const Key('tour-next')));
      await tester.pumpAndSettle();
      steps++;
    }
    expect(steps, greaterThanOrEqualTo(4));
    expect(c.read(sharedPreferencesProvider).getBool('home_tour_done'), true);
    // The home works as before afterwards.
    await tester.ensureVisible(find.byKey(const Key('money-out')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('money-out')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dir-switch')), findsOneWidget);
  });

  testWidgets('the number pad steps aside while the keyboard is up', (
    tester,
  ) async {
    await _home(tester);
    await tester.tap(find.byKey(const Key('money-out')));
    await tester.pumpAndSettle();
    expect(find.byType(NumberPad), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(find.byType(NumberPad), findsNothing);
    expect(find.byKey(const Key('kharcha-item')).hitTestable(), findsOneWidget);
    // The amount box stays in view so people see where the amount goes.
    expect(find.byKey(const Key('amount-box')).hitTestable(), findsOneWidget);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(find.byType(NumberPad), findsOneWidget);
  });

  testWidgets('an item is needed', (tester) async {
    await _home(tester);
    await tester.tap(find.byKey(const Key('money-out')));
    await tester.pumpAndSettle();
    await _type(tester, '200');
    await _save(tester);
    expect(find.text('Write what it was'), findsOneWidget);
  });

  testWidgets('a picked type is enough, the note can stay empty', (
    tester,
  ) async {
    await _home(tester);
    await tester.tap(find.byKey(const Key('money-out')));
    await tester.pumpAndSettle();
    await _type(tester, '1000');
    await _show(tester, find.text('Grocery'));
    await tester.tap(find.text('Grocery'));
    await _save(tester);
    expect(find.text('Write what it was'), findsNothing);
    expect(_leftText(tester), '74,900');
  });

  testWidgets('paisa aaya for the house raises what is left', (tester) async {
    await _home(tester);
    await tester.tap(find.byKey(const Key('money-in')));
    await tester.pumpAndSettle();
    await _type(tester, '2000');
    await tester.enterText(find.byKey(const Key('kharcha-item')), 'From Abbu');
    await _save(tester);
    expect(_leftText(tester), '77,900');
  });

  testWidgets('the out/in switch turns Money out into Money in', (
    tester,
  ) async {
    await _home(tester);
    await tester.tap(find.byKey(const Key('money-out')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dir-in')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('Money in')),
      findsOneWidget,
    );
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

  testWidgets(
    'no budget still has the one book; business keeps I gave / I got',
    (tester) async {
      await _home(tester, space: 'p');
      expect(find.byKey(const Key('money-out')), findsOneWidget);
      expect(find.byKey(const Key('set-budget')), findsOneWidget);
      expect(find.text('I gave money'), findsNothing);
      await _home(tester, space: 'b');
      expect(find.byKey(const Key('money-out')), findsNothing);
      expect(find.text('I gave money'), findsOneWidget);
    },
  );

  testWidgets('the owner sets the budget from the menu', (tester) async {
    await _home(tester, space: 'p');
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Monthly expense book'));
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
    await tester.scrollUntilVisible(
      find.text('Electricity bill'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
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
    expect(find.text('1,00,000'), findsWidgets);
    await tester.tap(find.byKey(const Key('month-back')));
    await tester.pumpAndSettle();
    expect(find.text('No budget set for this month'), findsOneWidget);
  });

  testWidgets('a row can be deleted', (tester) async {
    await _home(tester);
    await tester.tap(find.text('Spent'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Electricity bill'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Electricity bill').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Electricity bill').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Electricity bill'), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const Key('kharcha-left')),
      -300,
      scrollable: find.byType(Scrollable).last,
    );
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
    await tester.scrollUntilVisible(
      find.text('Electricity bill'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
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

  test('typed amounts with decimals', () {
    expect(paisaFromTyped('1250'), 125000);
    expect(paisaFromTyped('1250.5'), 125050);
    expect(paisaFromTyped('0.75'), 75);
    expect(paisaFromTyped('12.'), 1200);
    expect(paisaFromTyped(''), isNull);
    expect(paisaFromTyped('1.234'), isNull);
    expect(typedFromPaisa(125050), '1250.5');
    expect(typedFromPaisa(125005), '1250.05');
    expect(typedFromPaisa(125000), '1250');
  });

  testWidgets('the amount box shows a hint, then the amount with paisa', (
    tester,
  ) async {
    await _home(tester);
    await tester.tap(find.byKey(const Key('money-out')));
    await tester.pumpAndSettle();
    final box = find.byKey(const Key('amount-box'));
    expect(
      find.descendant(of: box, matching: find.text('Enter amount')),
      findsOneWidget,
    );
    await _type(tester, '1250');
    await tester.tap(find.byKey(const Key('pad-dot')));
    await tester.pump();
    await _type(tester, '50');
    await tester.tap(find.byKey(const Key('pad-dot')));
    await _type(tester, '9');
    // A tap anywhere else closes the pad.
    await tester.tap(find.text('For whom?'));
    await tester.pumpAndSettle();
    expect(find.byType(NumberPad), findsNothing);
    expect(
      find.descendant(of: box, matching: find.text('1,250.50')),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(const Key('kharcha-item')), 'Daal');
    await _save(tester);
    expect(_leftText(tester), '74,649.50');
  });

  testWidgets('a new type is added to the book and picked', (tester) async {
    final repo = PreviewKharchaRepository();
    await _home(tester, repo: repo);
    await tester.tap(find.byKey(const Key('money-out')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('kharcha-item')), 'Mithai');
    await _show(tester, find.byKey(const Key('kind-new')));
    await tester.tap(find.byKey(const Key('kind-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('kind-name')), 'Guests');
    await tester.tap(find.byKey(const Key('kind-name-save')));
    await tester.pumpAndSettle();
    final chip = tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, 'Guests'),
    );
    expect(chip.selected, isTrue);
    await _type(tester, '700');
    await _save(tester);
    final rows = await repo.month('f', monthOf(DateTime.now()));
    expect(rows.firstWhere((k) => k.item == 'Mithai').kind, 'Guests');
    expect((await repo.kinds('f')).map((k) => k.name), contains('Guests'));
  });

  testWidgets('the same type twice is refused', (tester) async {
    final repo = PreviewKharchaRepository();
    await _home(tester, repo: repo);
    await tester.tap(find.byKey(const Key('money-out')));
    await tester.pumpAndSettle();
    await _show(tester, find.byKey(const Key('kind-new')));
    await tester.tap(find.byKey(const Key('kind-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('kind-name')), 'milk');
    await tester.tap(find.byKey(const Key('kind-name-save')));
    await tester.pumpAndSettle();
    expect(find.text('That type is already in the list.'), findsOneWidget);
  });

  testWidgets('a book with no types picks a starting list', (tester) async {
    final repo = PreviewKharchaRepository();
    await repo.setBudget('p', 5000000);
    await _home(tester, space: 'p', repo: repo);
    await tester.tap(find.byKey(const Key('money-out')));
    await tester.pumpAndSettle();
    await _show(tester, find.byKey(const Key('preset-shop')));
    await tester.tap(find.byKey(const Key('preset-shop')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, 'Stock'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Salaries'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Milk'), findsNothing);
  });

  testWidgets('rename and remove a type', (tester) async {
    final repo = PreviewKharchaRepository();
    await _home(tester, repo: repo);
    await tester.tap(find.byKey(const Key('money-out')));
    await tester.pumpAndSettle();
    await _show(tester, find.byKey(const Key('kind-milk')));
    await tester.longPress(find.byKey(const Key('kind-milk')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('kind-rename')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('kind-name')), 'Doodh');
    await tester.tap(find.byKey(const Key('kind-name-save')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, 'Doodh'), findsOneWidget);
    final rows = await repo.month('f', monthOf(DateTime.now()));
    expect(rows.firstWhere((k) => k.item.startsWith('Milk')).kind, 'Doodh');

    await tester.longPress(find.byKey(const Key('kind-Doodh')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('kind-remove')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, 'Doodh'), findsNothing);
  });

  testWidgets('an attached invoice shows on the row and opens', (tester) async {
    final repo = PreviewKharchaRepository();
    final m = monthOf(DateTime.now());
    final atta = (await repo.month(
      'f',
      m,
    )).firstWhere((k) => k.item == 'Atta 20 kg');
    await repo.attachReceipt(
      atta,
      const ReceiptFile(bytes: _png, name: 'receipt.jpg'),
    );
    await _home(tester, repo: repo);
    await tester.tap(find.text('Spent'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(Key('has-receipt-${atta.id}')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.byKey(Key('has-receipt-${atta.id}')), findsOneWidget);
    await tester.ensureVisible(find.text('Atta 20 kg').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Atta 20 kg').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('receipt-view')));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);

    final after = (await repo.month('f', m)).firstWhere((k) => k.id == atta.id);
    await repo.removeReceipt(after);
    final gone = (await repo.month('f', m)).firstWhere((k) => k.id == atta.id);
    expect(gone.hasReceipt, isFalse);
  });

  testWidgets('money in from a person lowers what they owe', (tester) async {
    await _home(tester);
    expect(
      tester.widget<Text>(find.byKey(const Key('book-will-get'))).data,
      '3,500',
    );
    await tester.tap(find.byKey(const Key('money-in')));
    await tester.pumpAndSettle();
    await _type(tester, '1000');
    await _show(tester, find.widgetWithText(ChoiceChip, 'Rafiq Tailor'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Rafiq Tailor'));
    await tester.pumpAndSettle();
    await _save(tester);
    expect(_leftText(tester), _left);
    expect(
      tester.widget<Text>(find.byKey(const Key('book-will-get'))).data,
      '2,500',
    );
  });

  testWidgets('a person entry keeps its type and invoice', (tester) async {
    final c = await _home(tester);
    await tester.tap(find.byKey(const Key('money-out')));
    await tester.pumpAndSettle();
    await _show(tester, find.widgetWithText(ChoiceChip, 'Ahmed Mamu'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Ahmed Mamu'));
    await tester.pumpAndSettle();
    await _show(tester, find.text('Grocery'));
    await tester.tap(find.text('Grocery'));
    await _type(tester, '750');
    await _save(tester);
    final ledger = c.read(ledgerRepositoryProvider);
    final ahmed = (await ledger.partiesWithBalances('f'))
        .firstWhere((p) => p.party.name == 'Ahmed Mamu');
    var e = (await ledger.entriesForParty(ahmed.party.id))
        .firstWhere((e) => e.amountPaisa == 75000);
    expect(e.kind, 'grocery');
    final path = await c
        .read(kharchaRepositoryProvider)
        .uploadEntryReceipt(
          'f',
          e.id,
          const ReceiptFile(bytes: _png, name: 'r.jpg'),
        );
    await ledger.setEntryReceipt(e, path);
    e = (await ledger.entriesForParty(ahmed.party.id))
        .firstWhere((x) => x.id == e.id);
    expect(e.hasReceipt, isTrue);
    await tester.pumpAndSettle();
    expect(find.byKey(Key('has-receipt-${e.id}')), findsOneWidget);
  });

  testWidgets('this month shows a retry when it fails to load', (tester) async {
    final repo = _Failing();
    await _home(tester, repo: repo);
    expect(find.text('Try again'), findsWidgets);
    expect(find.byKey(const Key('money-out')), findsOneWidget);
    repo.fail = false;
    await tester.tap(find.text('Try again').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('kharcha-left')), findsOneWidget);
  });
}

// A 1x1 transparent PNG.
const _png = <int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
];
