// Settings > Delete account: warns what happens, can be cancelled, and when
// confirmed deletes the account and signs out. A failure keeps the person in.
import 'package:duebook/features/auth/auth_repository.dart';
import 'package:duebook/features/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/pump_app.dart';

class _Offline extends PreviewAuthRepository {
  @override
  Future<void> deleteAccount() async =>
      throw const AuthFailure(AuthFailureKind.network);
}

void _phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _openDialog(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('delete-account')));
  await tester.tap(find.byKey(const Key('delete-account')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('delete account warns, can be cancelled, then signs out', (
    tester,
  ) async {
    _phoneSize(tester);
    final repo = PreviewAuthRepository();
    await tester.runAsync(
      () => repo.signIn(email: 'ali@example.com', password: 'x12345678'),
    );
    await pumpScreen(
      tester,
      const SettingsScreen(),
      overrides: [authRepositoryProvider.overrideWithValue(repo)],
    );
    await tester.pumpAndSettle();

    await _openDialog(tester);
    expect(find.textContaining('This cannot be undone'), findsOneWidget);
    expect(find.textContaining('Deleted user'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.currentUser, isNotNull);

    await _openDialog(tester);
    await tester.tap(find.byKey(const Key('delete-account-confirm')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pumpAndSettle();
    expect(repo.currentUser, isNull);
    expect(find.text('Your account has been deleted.'), findsOneWidget);
  });

  testWidgets('a failed delete shows the error and keeps the login', (
    tester,
  ) async {
    _phoneSize(tester);
    final repo = _Offline();
    await tester.runAsync(
      () => repo.signIn(email: 'ali@example.com', password: 'x12345678'),
    );
    await pumpScreen(
      tester,
      const SettingsScreen(),
      overrides: [authRepositoryProvider.overrideWithValue(repo)],
    );
    await tester.pumpAndSettle();

    await _openDialog(tester);
    await tester.tap(find.byKey(const Key('delete-account-confirm')));
    await tester.pumpAndSettle();
    expect(
      find.text('Something went wrong. Please try again.'),
      findsOneWidget,
    );
    expect(repo.currentUser, isNotNull);
  });
}
