import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Non secret preferences. Secrets (PIN hash) live in secure storage instead.
class AppSettings {
  const AppSettings({
    this.onboardingDone = false,
    this.languageCode = 'en',
    this.simpleMode = false,
    this.biometricEnabled = false,
    this.autoLockSeconds = 60,
    this.pinOff = false,
  });

  final bool onboardingDone;
  final String languageCode;
  final bool simpleMode;
  final bool biometricEnabled;

  /// 0 locks as soon as the app goes to the background, -1 never locks.
  final int autoLockSeconds;

  /// The person chose not to use a PIN: no lock screen on this phone.
  final bool pinOff;

  Locale get locale => Locale(languageCode);

  AppSettings copyWith({
    bool? onboardingDone,
    String? languageCode,
    bool? simpleMode,
    bool? biometricEnabled,
    int? autoLockSeconds,
    bool? pinOff,
  }) {
    return AppSettings(
      onboardingDone: onboardingDone ?? this.onboardingDone,
      languageCode: languageCode ?? this.languageCode,
      simpleMode: simpleMode ?? this.simpleMode,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      autoLockSeconds: autoLockSeconds ?? this.autoLockSeconds,
      pinOff: pinOff ?? this.pinOff,
    );
  }
}

/// Provided from main() after SharedPreferences has loaded.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('Override in ProviderScope'),
);

class AppSettingsNotifier extends Notifier<AppSettings> {
  static const _kOnboarding = 'onboarding_done';
  static const _kLanguage = 'language';
  static const _kSimple = 'simple_mode';
  static const _kBiometric = 'biometric';
  static const _kAutoLock = 'auto_lock_seconds';
  static const _kPinOff = 'pin_off';

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  AppSettings build() {
    final p = _prefs;
    return AppSettings(
      onboardingDone: p.getBool(_kOnboarding) ?? false,
      languageCode: p.getString(_kLanguage) ?? 'en',
      simpleMode: p.getBool(_kSimple) ?? false,
      biometricEnabled: p.getBool(_kBiometric) ?? false,
      autoLockSeconds: p.getInt(_kAutoLock) ?? 60,
      pinOff: p.getBool(_kPinOff) ?? false,
    );
  }

  Future<void> setOnboardingDone() async {
    state = state.copyWith(onboardingDone: true);
    await _prefs.setBool(_kOnboarding, true);
  }

  Future<void> setLanguage(String code) async {
    state = state.copyWith(languageCode: code);
    await _prefs.setString(_kLanguage, code);
  }

  Future<void> setSimpleMode(bool on) async {
    state = state.copyWith(simpleMode: on);
    await _prefs.setBool(_kSimple, on);
  }

  Future<void> setBiometric(bool on) async {
    state = state.copyWith(biometricEnabled: on);
    await _prefs.setBool(_kBiometric, on);
  }

  Future<void> setAutoLock(int seconds) async {
    state = state.copyWith(autoLockSeconds: seconds);
    await _prefs.setInt(_kAutoLock, seconds);
  }

  Future<void> setPinOff(bool off) async {
    state = state.copyWith(pinOff: off, biometricEnabled: off ? false : null);
    await _prefs.setBool(_kPinOff, off);
    if (off) await _prefs.setBool(_kBiometric, false);
  }

  /// Called on sign out. Keeps language and display choices, drops security
  /// ones, so the next person on this phone chooses about a PIN again.
  /// Called on sign out. Turns off fingerprint unlock. A "Don't use a PIN"
  /// choice stays, so this phone does not ask for a PIN again next time.
  Future<void> resetSecurity() async {
    state = state.copyWith(biometricEnabled: false);
    await _prefs.setBool(_kBiometric, false);
  }
}

final appSettingsProvider = NotifierProvider<AppSettingsNotifier, AppSettings>(
  AppSettingsNotifier.new,
);
