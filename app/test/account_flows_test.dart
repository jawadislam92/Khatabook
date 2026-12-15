// The whole app with its router: sign out, delete account, forgot PIN and
// turning the PIN off must each land on a real screen, never a blank one.
import 'package:duebook/app.dart';
import 'package:duebook/core/router/app_router.dart';
import 'package:duebook/core/security/pin_store.dart';
import 'package:duebook/core/security/secure_store.dart';
import 'package:duebook/core/settings/app_settings.dart';
import 'package:duebook/features/auth/auth_repository.dart';
import 'package:duebook/features/auth/auth_screen.dart';
import 'package:duebook/features/lock/lock_screen.dart';
import 'package:duebook/features/lock/set_pin_screen.dart';
import 'package:duebook/features/settings/settings_screen.dart';
import 'package:duebook/features/spaces/spaces_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _start(
  WidgetTester tester, {
  required bool withPin,
}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({
    'onboarding_done': true,
    'home_tour_done': true,
    'business_tour_done': true,
  });
  final prefs = await SharedPreferences.getInstance();
  final secure = MemorySecureStore();
  final repo = PreviewAuthRepository();
  await tester.runAsync(
    () => repo.signIn(email: 'ali@example.com', password: 'x12345678'),
  );
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      secureStoreProvider.overrideWithValue(secure),
      authRepositoryProvider.overrideWithValue(repo),
    ],
    retry: (_, _) => null,
  );
  addTearDown(container.dispose);
  if (withPin) {
    await tester.runAsync(
      () => container.read(pinStoreProvider).setPin('1234'),
    );
  }
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const DuebookApp()),
  );
  await _settle(tester);
  return container;
}

/// Lets the preview repository's short delays finish, then settles.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pumpAndSettle();
  }
}

Future<void> _unlock(WidgetTester tester) async {
  expect(find.byType(LockScreen), findsOneWidget);
  for (final d in ['1', '2', '3', '4']) {
    await tester.tap(find.text(d).last);
    await tester.pump();
  }
  await _settle(tester);
}

Future<void> _openSettings(WidgetTester tester, ProviderContainer c) async {
  c.read(routerProvider).push('/settings');
  await _settle(tester);
  expect(find.byType(SettingsScreen), findsOneWidget);
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await _settle(tester);
}

void main() {
  setUp(() {
    // The deep link plugin has no test version; answer it with nothing.
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in [
      'com.llfbandit.app_links/messages',
      'com.llfbandit.app_links/events',
    ]) {
      m.setMockMethodCallHandler(MethodChannel(name), (_) async => null);
    }
  });

  testWidgets('first sign in can skip the PIN and goes to the books', (
    tester,
  ) async {
    final c = await _start(tester, withPin: false);
    expect(find.byType(SetPinScreen), findsOneWidget);
    await _tapKey(tester, 'skip-pin');
    expect(find.byType(SpacesScreen), findsOneWidget);
    expect(c.read(appSettingsProvider).pinOff, isTrue);
  });

  testWidgets('the PIN can be turned off in Settings and on again', (
    tester,
  ) async {
    final c = await _start(tester, withPin: true);
    await _unlock(tester);
    await _openSettings(tester, c);

    await _tapKey(tester, 'pin-switch');
    await _tapKey(tester, 'pin-off-confirm');
    expect(c.read(appSettingsProvider).pinOff, isTrue);
    expect(
      await tester.runAsync(() => c.read(pinStoreProvider).isSet),
      isFalse,
    );
    expect(find.byType(SettingsScreen), findsOneWidget);

    await _tapKey(tester, 'pin-switch');
    expect(find.byType(SetPinScreen), findsOneWidget);
    for (var round = 0; round < 2; round++) {
      for (final d in ['5', '6', '7', '8']) {
        await tester.ensureVisible(find.text(d).last);
        await tester.tap(find.text(d).last);
        await tester.pump();
      }
      await tester.ensureVisible(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await _settle(tester);
    }
    // Back on Settings, with the PIN in use.
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(c.read(appSettingsProvider).pinOff, isFalse);
    expect(await tester.runAsync(() => c.read(pinStoreProvider).isSet), isTrue);
  });

  testWidgets('delete account ends on the sign in screen', (tester) async {
    final c = await _start(tester, withPin: true);
    await _unlock(tester);
    await _openSettings(tester, c);
    await _tapKey(tester, 'delete-account');
    await _tapKey(tester, 'delete-account-confirm');
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(find.text('Your account has been deleted.'), findsOneWidget);
    expect(c.read(authRepositoryProvider).currentUser, isNull);
    expect(
      await tester.runAsync(() => c.read(pinStoreProvider).isSet),
      isFalse,
    );
  });

  testWidgets('sign out from Settings ends on the sign in screen', (
    tester,
  ) async {
    final c = await _start(tester, withPin: true);
    await _unlock(tester);
    await _openSettings(tester, c);
    await tester.ensureVisible(find.text('Sign out').first);
    await tester.tap(find.text('Sign out').first);
    await _settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await _settle(tester);
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(c.read(authRepositoryProvider).currentUser, isNull);
  });

  testWidgets('no PIN stays chosen after signing out and in again', (
    tester,
  ) async {
    final c = await _start(tester, withPin: false);
    await _tapKey(tester, 'skip-pin');
    await _openSettings(tester, c);
    await tester.ensureVisible(find.text('Sign out').first);
    await tester.tap(find.text('Sign out').first);
    await _settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await _settle(tester);
    expect(find.byType(AuthScreen), findsOneWidget);
    await tester.runAsync(
      () => c
          .read(authRepositoryProvider)
          .signIn(email: 'ali@example.com', password: 'x12345678'),
    );
    await _settle(tester);
    expect(find.byType(SetPinScreen), findsNothing);
    expect(find.byType(SpacesScreen), findsOneWidget);
    expect(c.read(appSettingsProvider).pinOff, isTrue);
  });

  testWidgets('forgot PIN signs out instead of asking for a new PIN', (
    tester,
  ) async {
    final c = await _start(tester, withPin: true);
    expect(find.byType(LockScreen), findsOneWidget);
    await tester.tap(find.textContaining('Forgot PIN'));
    await _settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await _settle(tester);
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(c.read(authRepositoryProvider).currentUser, isNull);
  });
}
