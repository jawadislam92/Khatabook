// Standalone test build. Only sample repositories, never live accounts.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:duebook/app.dart';
import 'package:duebook/core/config/app_config.dart';
import 'package:duebook/core/offline/offline_sync.dart';
import 'package:duebook/core/offline/local_store.dart';
import 'package:duebook/core/settings/app_settings.dart';
import 'package:duebook/features/auth/auth_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppConfig.isConfigured) {
    throw StateError('Voice preview requires sample data');
  }
  final prefs = await SharedPreferences.getInstance();
  if (!prefs.containsKey('onboarding_done')) {
    await prefs.setBool('onboarding_done', true);
    await prefs.setBool('pin_off', true);
  }
  final sync = OfflineSync(store: MemoryLocalStore(), watchConnectivity: false);
  await sync.start();
  final auth = PreviewAuthRepository();
  await auth.signIn(email: 'preview@example.com', password: 'preview');
  runApp(
    ProviderScope(
      overrides: [
        offlineSyncProvider.overrideWith((ref) => sync),
        sharedPreferencesProvider.overrideWithValue(prefs),
        authRepositoryProvider.overrideWithValue(auth),
      ],
      child: const DuebookApp(),
    ),
  );
}
