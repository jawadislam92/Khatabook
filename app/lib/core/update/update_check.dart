import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';
import '../theme/tokens.dart';

/// A newer Android build published on the website.
class AppUpdate {
  const AppUpdate({required this.build, required this.apkUrl, this.notes});
  final int build;
  final String apkUrl;
  final String? notes;
}

/// Where the app learns about new versions. The website holds
/// `version.json` like {"build": 3, "apk": "https://.../duebook.apk",
/// "notes": "..."} next to the APK. No Play Store needed.
abstract class UpdateSource {
  Future<int> currentBuild();
  Future<AppUpdate?> latest();

  /// True when Google Play installed this copy. Play signs the app with
  /// its own key, so the website APK cannot install over it; Play gives
  /// those people their updates instead.
  Future<bool> installedFromPlay();
}

/// The package name of the Play Store app, as Android reports the installer.
const playStoreInstaller = 'com.android.vending';

class WebsiteUpdateSource implements UpdateSource {
  static const url = 'https://duebook.sparkingasia.com/version.json';

  @override
  Future<int> currentBuild() async =>
      int.tryParse((await PackageInfo.fromPlatform()).buildNumber) ?? 0;

  @override
  Future<bool> installedFromPlay() async =>
      (await PackageInfo.fromPlatform()).installerStore == playStoreInstaller;

  @override
  Future<AppUpdate?> latest() async {
    final r = await http
        .get(Uri.parse(url), headers: {'Cache-Control': 'no-cache'})
        .timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) return null;
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    final build = (j['build'] as num?)?.toInt();
    final apk = j['apk'] as String?;
    if (build == null || apk == null || !apk.startsWith('https://')) {
      return null;
    }
    return AppUpdate(build: build, apkUrl: apk, notes: j['notes'] as String?);
  }
}

final updateSourceProvider = Provider<UpdateSource>(
  (_) => WebsiteUpdateSource(),
);

/// The update to offer, or null. Only Android installs APKs from the
/// website, and only copies that did not come from Play; anywhere else,
/// and on any failure, it stays quiet.
final availableUpdateProvider = FutureProvider<AppUpdate?>((ref) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  try {
    final source = ref.watch(updateSourceProvider);
    if (await source.installedFromPlay()) return null;
    final latest = await source.latest();
    if (latest == null) return null;
    return latest.build > await source.currentBuild() ? latest : null;
  } catch (_) {
    return null;
  }
});

const _play = MethodChannel('rozbook/play');
final _playInstall = FutureProvider<bool>(
  (ref) async =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      await ref.watch(updateSourceProvider).installedFromPlay(),
);

class _PlayBanner extends StatefulWidget {
  const _PlayBanner();
  @override
  State<_PlayBanner> createState() => _PlayBannerState();
}

class _PlayBannerState extends State<_PlayBanner> {
  String status = 'none';
  bool pending = false;

  @override
  void initState() {
    super.initState();
    _play.setMethodCallHandler((call) async {
      if (mounted && call.method == 'state') {
        setState(() => status = call.arguments as String);
      }
    });
    _run('check');
  }

  @override
  void dispose() {
    _play.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _run(String action) async {
    if (pending) return;
    pending = true;
    try {
      final next = await _play.invokeMethod<String>(action);
      if (mounted) setState(() => status = next ?? 'none');
    } catch (_) {
      if (mounted && action != 'check') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).errorGeneric)),
        );
      }
    } finally {
      pending = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (status == 'none') return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    final ur = Localizations.localeOf(context).languageCode == 'ur';
    final ready = status == 'ready';
    return Card(
      child: ListTile(
        leading: const Icon(Icons.system_update),
        title: Text(
          status == 'busy'
              ? (ur ? 'اپ ڈیٹ ڈاؤن لوڈ ہو رہی ہے' : 'Downloading update…')
              : l.updateReady,
        ),
        trailing: status == 'busy'
            ? null
            : TextButton(
                onPressed: () => _run(ready ? 'complete' : 'start'),
                child: Text(
                  ready ? (ur ? 'دوبارہ شروع کریں' : 'Restart') : l.updateNow,
                ),
              ),
      ),
    );
  }
}

/// "A new version is ready" with an Update button. Shows nothing when
/// there is no newer build.
class UpdateBanner extends ConsumerWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(_playInstall).value == true) return const _PlayBanner();
    final update = ref.watch(availableUpdateProvider).value;
    if (update == null) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    return Card(
      color: Tokens.primary.withValues(alpha: 0.10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Tokens.radius),
        side: const BorderSide(color: Tokens.primary, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Tokens.s3),
        child: Row(
          children: [
            const Icon(Icons.system_update, color: Tokens.primary),
            const SizedBox(width: Tokens.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.updateReady,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (update.notes != null && update.notes!.isNotEmpty)
                    Text(update.notes!, style: text.bodyMedium),
                ],
              ),
            ),
            FilledButton(
              // The theme makes buttons full width; this one sits in a row.
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () => launchUrl(
                Uri.parse(update.apkUrl),
                mode: LaunchMode.externalApplication,
              ),
              child: Text(l.updateNow),
            ),
          ],
        ),
      ),
    );
  }
}
