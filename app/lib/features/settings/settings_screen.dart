import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/offline/offline_sync.dart';
import '../../core/config/app_config.dart';
import '../../core/security/app_lock.dart';
import '../../core/security/pin_store.dart';
import '../../core/push/push_service.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/screen_scaffold.dart';
import '../../l10n/app_localizations.dart';
import '../auth/auth_repository.dart';
import '../lock/set_pin_screen.dart';
import '../spaces/spaces_repository.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final s = ref.watch(appSettingsProvider);
    final n = ref.read(appSettingsProvider.notifier);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final family = ref
        .watch(mySpacesProvider)
        .value
        ?.where((b) => b.kind == SpaceKind.group && !b.businessEnabled)
        .firstOrNull;
    final business = ref
        .watch(mySpacesProvider)
        .value
        ?.where((b) => b.businessEnabled)
        .firstOrNull;

    Widget section(String title, IconData icon, Color color) => Padding(
      padding: const EdgeInsets.fromLTRB(0, Tokens.s5, 0, Tokens.s2),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 18, color: Colors.white),
          ),
          const SizedBox(width: Tokens.s3),
          Text(
            title,
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );

    return ScreenScaffold(
      title: l.settings,
      children: [
        section(l.settingsDisplay, Icons.palette_rounded, Tokens.violet),
        Card(
          child: Column(
            children: [
              SwitchListTile(
                title: Text(l.settingsSimpleMode),
                subtitle: Text(l.settingsSimpleModeHint),
                value: s.simpleMode,
                onChanged: n.setSimpleMode,
              ),
              const Divider(height: 1),
              // Buttons under the label, so they fit with big text too.
              ListTile(
                title: Text(l.settingsLanguage),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: Tokens.s2),
                  child: SegmentedButton<String>(
                    segments: [
                      ButtonSegment(
                        value: 'en',
                        label: Text(l.languageEnglish),
                      ),
                      ButtonSegment(value: 'ur', label: Text(l.languageUrdu)),
                    ],
                    selected: {s.languageCode},
                    onSelectionChanged: (v) => n.setLanguage(v.first),
                  ),
                ),
              ),
              // The tour is on a family book's home, so it needs one.
              if (family != null || business != null) ...[
                const Divider(height: 1),
                ListTile(
                  key: const Key('walk-me-through'),
                  leading: const Icon(Icons.tour_outlined),
                  title: Text(l.walkMeThrough),
                  subtitle: Text(
                    family != null ? l.walkMeThroughHelp : business!.name,
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    family != null
                        ? '/space/${family.id}?tour=1'
                        : '/business/${business!.id}?tour=1',
                  ),
                ),
                if (family != null && business != null) ...[
                  const Divider(height: 1),
                  ListTile(
                    key: const Key('walk-me-through-business'),
                    leading: const Icon(Icons.tour_outlined),
                    title: Text(l.walkMeThrough),
                    subtitle: Text(business.name),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () =>
                        context.push('/business/${business.id}?tour=1'),
                  ),
                ],
              ],
            ],
          ),
        ),
        section(l.settingsSecurity, Icons.shield_rounded, Tokens.primary),
        Card(
          child: Column(
            children: [
              SwitchListTile(
                key: const Key('pin-switch'),
                title: Text(l.settingsUsePin),
                subtitle: Text(l.settingsUsePinHint),
                value: !s.pinOff,
                // Turning it on opens Set PIN over Settings; the PIN is in
                // use only once saved, and Back leaves it off.
                onChanged: (on) =>
                    on ? _turnPinOn(context, ref) : _turnPinOff(context, ref),
              ),
              if (!s.pinOff) ...[
                const Divider(height: 1),
                SwitchListTile(
                  title: Text(l.settingsBiometric),
                  value: s.biometricEnabled,
                  onChanged: n.setBiometric,
                ),
                const Divider(height: 1),
                ListTile(
                  title: Text(l.settingsAutoLock),
                  trailing: DropdownButton<int>(
                    value: s.autoLockSeconds,
                    underline: const SizedBox.shrink(),
                    items: [
                      DropdownMenuItem(
                        value: 0,
                        child: Text(l.autoLockImmediately),
                      ),
                      DropdownMenuItem(
                        value: 60,
                        child: Text(l.autoLockOneMinute),
                      ),
                      DropdownMenuItem(
                        value: 300,
                        child: Text(l.autoLockFiveMinutes),
                      ),
                      DropdownMenuItem(value: -1, child: Text(l.autoLockNever)),
                    ],
                    onChanged: (v) => v == null ? null : n.setAutoLock(v),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  title: Text(l.settingsChangePin),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openSetPin(context),
                ),
              ],
            ],
          ),
        ),
        section(l.settingsAccount, Icons.person_rounded, Tokens.indigo),
        if (ref.watch(currentUserProvider).value?.isGuest ?? false) ...[
          const _ConnectGoogleCard(),
          const SizedBox(height: Tokens.s3),
        ],
        Card(
          child: Column(
            children: [
              ListTile(
                leading: Icon(Icons.logout, color: scheme.error),
                title: Text(l.signOut, style: TextStyle(color: scheme.error)),
                subtitle: Text(
                  ref.watch(currentUserProvider).value?.email ?? '',
                ),
                onTap: () => _signOut(context, ref),
              ),
              const Divider(height: 1),
              ListTile(
                key: const Key('delete-account'),
                leading: Icon(
                  Icons.person_remove_outlined,
                  color: scheme.error,
                ),
                title: Text(
                  l.deleteAccount,
                  style: TextStyle(color: scheme.error),
                ),
                subtitle: Text(l.deleteAccountHint),
                onTap: () => _deleteAccount(context, ref),
              ),
            ],
          ),
        ),
        section(l.settingsAbout, Icons.info_rounded, Tokens.saffronDeep),
        Text(
          l.version(AppConfig.appVersion),
          style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(
          [
            (ref.read(currentUserProvider).value?.isGuest ?? false)
                ? l.guestSignOutWarning
                : l.signOutConfirm,
            if (ref.read(offlineSyncProvider).pending.isNotEmpty)
              l.signOutPending(ref.read(offlineSyncProvider).pending.length),
          ].join('\n\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.signOut),
          ),
        ],
      ),
    );
    if (yes != true) return;
    await signOutAndForget(ref);
  }

  /// Set PIN as a plain page over Settings. A router page would be rebuilt
  /// from scratch when the PIN is saved (the lock state changes) and never
  /// close.
  Future<void> _openSetPin(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (ctx) => SetPinScreen(onDone: () => Navigator.of(ctx).pop()),
    ),
  );

  Future<void> _turnPinOn(BuildContext context, WidgetRef ref) async {
    final settings = ref.read(appSettingsProvider.notifier);
    final pin = ref.read(pinStoreProvider);
    await _openSetPin(context);
    // Changed only after Set PIN has closed, so the router leaves it alone.
    if (await pin.isSet) await settings.setPinOff(false);
  }

  Future<void> _turnPinOff(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.pinOffTitle),
        content: Text(l.pinOffBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            key: const Key('pin-off-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.pinOffConfirm),
          ),
        ],
      ),
    );
    if (yes != true) return;
    // Settings first, so the router does not ask for a new PIN.
    await ref.read(appSettingsProvider.notifier).setPinOff(true);
    await ref.read(pinStoreProvider).clear();
    await ref.read(appLockProvider.notifier).pinWasCleared();
  }

  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final messenger = ScaffoldMessenger.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.deleteAccount),
        content: SingleChildScrollView(child: Text(l.deleteAccountWarning)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            key: const Key('delete-account-confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.deleteAccountConfirm),
          ),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const CircularProgressIndicator(),
              const SizedBox(width: Tokens.s4),
              Expanded(child: Text(l.deleteAccountWorking)),
            ],
          ),
        ),
      ),
    );
    // Read everything now: once the login ends, the router leaves this
    // screen and its ref can no longer be used.
    final auth = ref.read(authRepositoryProvider);
    final push = ref.read(pushServiceProvider);
    try {
      // Stop pushes to this phone while the login still works.
      try {
        await push.signedOut();
      } catch (_) {}
      await auth.deleteAccount();
    } on AuthFailure {
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text(l.errorGeneric)));
      return;
    }
    // Close the progress box while this screen is still there. Signing out
    // first would change the screen under it and this pop would then remove
    // the sign in screen, leaving a blank page.
    navigator.pop();
    messenger.showSnackBar(SnackBar(content: Text(l.deleteAccountDone)));
    await signOutAndForget(ref, pushDone: true);
  }
}

/// Ends the login and removes this person's PIN, security choices and saved
/// offline data from the phone. Everything is read from [ref] before the
/// sign out, because the screen that owns [ref] goes away with the login.
Future<void> signOutAndForget(WidgetRef ref, {bool pushDone = false}) async {
  final auth = ref.read(authRepositoryProvider);
  final push = ref.read(pushServiceProvider);
  final pin = ref.read(pinStoreProvider);
  final settings = ref.read(appSettingsProvider.notifier);
  final lock = ref.read(appLockProvider.notifier);
  final offline = ref.read(offlineSyncProvider);
  if (!pushDone) {
    try {
      await push.signedOut();
    } catch (_) {}
  }
  try {
    await auth.signOut();
  } catch (_) {}
  await pin.clear();
  await settings.resetSecurity();
  await lock.pinWasCleared();
  // The next person on this phone must not see this person's saved data.
  await offline.clearAll();
}

/// Shown to someone who joined with only a name: connect Google so the
/// login is not lost with the phone.
class _ConnectGoogleCard extends ConsumerStatefulWidget {
  const _ConnectGoogleCard();

  @override
  ConsumerState<_ConnectGoogleCard> createState() => _ConnectGoogleCardState();
}

class _ConnectGoogleCardState extends ConsumerState<_ConnectGoogleCard> {
  var _busy = false;

  Future<void> _connect() async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await ref.read(authRepositoryProvider).connectGoogle();
      messenger.showSnackBar(SnackBar(content: Text(l.googleConnected)));
    } on AuthFailure catch (f) {
      if (f.kind != AuthFailureKind.cancelled) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              f.kind == AuthFailureKind.googleInUse
                  ? l.errorGoogleInUse
                  : l.errorGeneric,
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Tokens.radius),
        side: const BorderSide(color: Tokens.saffronDeep, width: 2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Tokens.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.guestSafeTitle,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: Tokens.s1),
            Text(l.guestSafeBody),
            const SizedBox(height: Tokens.s3),
            FilledButton.icon(
              onPressed: _busy ? null : _connect,
              icon: const Icon(Icons.g_mobiledata),
              label: Text(l.guestConnectGoogle),
            ),
          ],
        ),
      ),
    );
  }
}
