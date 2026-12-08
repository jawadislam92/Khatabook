import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart' show ImperativeRouteMatch;

import 'core/errors/error_reporter.dart';
import 'core/router/app_router.dart';
import 'core/settings/app_settings.dart';
import 'core/theme/app_theme.dart';
import 'core/push/push_service.dart';
import 'core/theme/tokens.dart';
import 'core/widgets/clear_of_system_bars.dart';
import 'core/offline/offline_strip.dart';
import 'features/auth/auth_repository.dart';
import 'features/invoices/invoices_repository.dart';
import 'features/jobs/jobs_repository.dart';
import 'features/ledger/ledger_repository.dart';
import 'core/offline/offline_sync.dart';
import 'features/auth/pending_invite.dart';
import 'features/groups/groups_models.dart';
import 'l10n/app_localizations.dart';

class DuebookApp extends ConsumerStatefulWidget {
  const DuebookApp({super.key});

  @override
  ConsumerState<DuebookApp> createState() => _DuebookAppState();
}

class _DuebookAppState extends ConsumerState<DuebookApp> {
  StreamSubscription<Uri>? _links;
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    // Back from the phone's settings, or internet is back: look again.
    _life = AppLifecycleListener(
      onResume: () => ref.read(pushServiceProvider).check(),
    );
    // Error reports say which screen was open.
    // A screen opened with push sits on top of the base location, so the
    // top match is the one on screen.
    ref.read(errorReporterProvider)?.currentScreen = () {
      final config = ref
          .read(routerProvider)
          .routerDelegate
          .currentConfiguration;
      final top = config.isEmpty ? null : config.last;
      return top is ImperativeRouteMatch
          ? top.matches.uri.path
          : config.uri.path;
    };
    // Every part that sends waiting changes must be ready from the start,
    // or changes of a kind whose screen was not opened yet would sit there.
    ref.read(ledgerRepositoryProvider);
    ref.read(jobsRepositoryProvider);
    ref.read(invoicesRepositoryProvider);
    unawaited(ref.read(offlineSyncProvider).flush());
    // Invite links open the join screen. Auth callbacks are handled by Supabase itself.
    try {
      final appLinks = AppLinks();
      _links = appLinks.uriLinkStream.listen(_onLink, onError: (_) {});
      unawaited(
        appLinks
            .getInitialLink()
            .then((u) => u == null ? null : _onLink(u))
            .catchError((_) {}),
      );
    } catch (_) {
      // Not supported on this platform (tests, some desktops).
    }
  }

  void _onLink(Uri uri) {
    if (uri.host == InviteLink.host &&
        uri.pathSegments.isNotEmpty &&
        uri.pathSegments.first == 'join') {
      final token = InviteLink.parse(uri.toString());
      if (token == null) return;
      // Kept until the person is signed in; the router then opens the
      // join screen. Someone already signed in goes there at once.
      ref.read(pendingInviteProvider.notifier).set(token);
      if (ref.read(currentUserProvider).value != null) {
        ref.read(routerProvider).push('/join?token=$token');
      }
    }
  }

  @override
  void dispose() {
    _life.dispose();
    _links?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final router = ref.watch(routerProvider);
    ref.listen(currentUserProvider, (_, next) {
      final id = next.value?.id;
      if (id != null) ref.read(pushServiceProvider).start(id);
    });
    final locale = settings.locale;

    return MaterialApp.router(
      onGenerateTitle: (ctx) => AppLocalizations.of(ctx).appTitle,
      scaffoldMessengerKey: appMessengerKey,
      routerConfig: router,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.build(
        brightness: Brightness.light,
        simpleMode: settings.simpleMode,
        locale: locale,
      ),
      darkTheme: AppTheme.build(
        brightness: Brightness.dark,
        simpleMode: settings.simpleMode,
        locale: locale,
      ),
      builder: (context, child) {
        // Simple mode scales text on top of whatever the phone already does,
        // and caps the total so layouts stay usable.
        final mq = MediaQuery.of(context);
        final system = mq.textScaler.scale(1);
        final factor = settings.simpleMode
            ? system * Tokens.simpleTextScale
            : system;
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(factor.clamp(0.8, 2.0)),
          ),
          // A tap on empty space anywhere hides the phone keyboard.
          child: GestureDetector(
            onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
            child: ClearOfSystemBars(
              child: Column(
                children: [
                  Expanded(child: child ?? const SizedBox.shrink()),
                  const OfflineStrip(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
