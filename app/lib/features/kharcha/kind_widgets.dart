import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import 'kharcha_labels.dart';
import 'kharcha_models.dart';
import 'kharcha_repository.dart';

/// Asks for a name (new or changed). Null when cancelled.
Future<String?> askKindName(BuildContext context, {String initial = ''}) {
  final l = AppLocalizations.of(context);
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(initial.isEmpty ? l.kharchaNewType : l.kharchaRenameType),
      content: TextField(
        key: const Key('kind-name'),
        controller: c,
        autofocus: true,
        maxLength: 40,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: l.kharchaTypeName,
          hintText: l.kharchaTypeNameHint,
        ),
        onSubmitted: (v) =>
            Navigator.pop(ctx, v.trim().isEmpty ? null : v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.cancel)),
        FilledButton(
          key: const Key('kind-name-save'),
          onPressed: () =>
              Navigator.pop(ctx, c.text.trim().isEmpty ? null : c.text.trim()),
          child: Text(l.save),
        ),
      ],
    ),
  );
}

bool _sameName(AppLocalizations l, List<KharchaType> list, String name) {
  final n = name.trim().toLowerCase();
  return list.any(
    (k) => k.name.toLowerCase() == n || kindLabel(l, k.name).toLowerCase() == n,
  );
}

void _say(BuildContext context, String text) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

/// Adds a type to the book's list. Returns it, or null.
Future<KharchaType?> addKind(
  BuildContext context,
  WidgetRef ref,
  String spaceId,
) async {
  final l = AppLocalizations.of(context);
  final name = await askKindName(context);
  if (name == null || !context.mounted) return null;
  final list = await ref.read(kharchaKindsProvider(spaceId).future);
  if (!context.mounted) return null;
  if (_sameName(l, list, name)) {
    _say(context, l.kharchaTypeExists);
    return null;
  }
  try {
    return await ref.read(kharchaRepositoryProvider).addKind(spaceId, name);
  } catch (_) {
    if (context.mounted) _say(context, l.errorGeneric);
    return null;
  }
}

/// Rename or remove one type.
Future<void> manageKind(
  BuildContext context,
  WidgetRef ref,
  KharchaType kind,
) async {
  final l = AppLocalizations.of(context);
  final action = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(
              kindLabel(l, kind.name),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          const Divider(),
          ListTile(
            key: const Key('kind-rename'),
            leading: const Icon(Icons.edit_outlined),
            title: Text(l.kharchaRenameType),
            onTap: () => Navigator.pop(ctx, 'rename'),
          ),
          ListTile(
            key: const Key('kind-remove'),
            leading: const Icon(
              Icons.remove_circle_outline,
              color: Tokens.give,
            ),
            title: Text(
              l.kharchaRemoveType,
              style: const TextStyle(color: Tokens.give),
            ),
            subtitle: Text(l.kharchaRemoveTypeHelp),
            onTap: () => Navigator.pop(ctx, 'remove'),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  final repo = ref.read(kharchaRepositoryProvider);
  try {
    if (action == 'rename') {
      final name = await askKindName(context, initial: kindLabel(l, kind.name));
      if (name == null || !context.mounted) return;
      if (name == kindLabel(l, kind.name)) return;
      final list = await ref.read(kharchaKindsProvider(kind.spaceId).future);
      if (!context.mounted) return;
      if (_sameName(l, [
        for (final k in list)
          if (k.id != kind.id) k,
      ], name)) {
        _say(context, l.kharchaTypeExists);
        return;
      }
      await repo.renameKind(kind, name);
    } else if (action == 'remove') {
      await repo.removeKind(kind);
    }
  } catch (_) {
    if (context.mounted) _say(context, l.errorGeneric);
  }
}

/// Shown when a book has no types yet: pick a starting list.
class KindPresetPicker extends ConsumerStatefulWidget {
  const KindPresetPicker({super.key, required this.spaceId, this.onPicked});
  final String spaceId;
  final VoidCallback? onPicked;

  @override
  ConsumerState<KindPresetPicker> createState() => _KindPresetPickerState();
}

class _KindPresetPickerState extends ConsumerState<KindPresetPicker> {
  bool _busy = false;

  IconData _icon(KindPreset p) => switch (p) {
    KindPreset.home => Icons.home_outlined,
    KindPreset.shop => Icons.storefront_outlined,
    KindPreset.office => Icons.business_center_outlined,
    KindPreset.personal => Icons.person_outline,
    KindPreset.trip => Icons.luggage_outlined,
    KindPreset.empty => Icons.edit_note,
  };

  Future<void> _pick(KindPreset p) async {
    final l = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      await ref
          .read(kharchaRepositoryProvider)
          .seedKinds(widget.spaceId, kindPresets[p]!);
      widget.onPicked?.call();
    } catch (_) {
      if (mounted) _say(context, l.errorGeneric);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.kharchaPickStart, style: text.bodyMedium),
        const SizedBox(height: Tokens.s2),
        Wrap(
          spacing: Tokens.s2,
          runSpacing: Tokens.s2,
          children: [
            for (final p in KindPreset.values)
              if (p != KindPreset.empty)
                ActionChip(
                  key: Key('preset-${p.name}'),
                  avatar: Icon(_icon(p), size: 18),
                  label: Text(presetLabel(l, p)),
                  onPressed: _busy ? null : () => _pick(p),
                ),
          ],
        ),
      ],
    );
  }
}
