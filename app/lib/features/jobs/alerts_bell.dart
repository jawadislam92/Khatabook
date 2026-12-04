import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/app_localizations.dart';
import 'jobs_repository.dart';

/// The bell that opens the list of alerts, with a red count of the ones not
/// opened yet. While the list cannot load, the bell still works.
class AlertsBell extends ConsumerWidget {
  const AlertsBell({super.key, this.color, this.size});
  final Color? color;
  final double? size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = (ref.watch(notificationsProvider).value ?? const [])
        .where((n) => n.unread)
        .length;
    return IconButton(
      key: const Key('alerts-bell'),
      tooltip: AppLocalizations.of(context).notifications,
      onPressed: () => context.push('/notifications'),
      icon: Badge(
        isLabelVisible: unread > 0,
        label: Text(unread > 99 ? '99+' : '$unread'),
        child: Icon(Icons.notifications_outlined, color: color, size: size),
      ),
    );
  }
}
