import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/tokens.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/load_error.dart';
import '../../l10n/app_localizations.dart';
import '../spaces/spaces_repository.dart';
import 'kharcha_models.dart';
import 'kharcha_labels.dart';
import 'kharcha_repository.dart';
import 'kind_widgets.dart';

/// Owner or manager: set the monthly budget, or turn the book off.
class BudgetSettingsScreen extends ConsumerStatefulWidget {
  const BudgetSettingsScreen({super.key, required this.spaceId});
  final String spaceId;

  @override
  ConsumerState<BudgetSettingsScreen> createState() =>
      _BudgetSettingsScreenState();
}

class _BudgetSettingsScreenState extends ConsumerState<BudgetSettingsScreen> {
  final _amount = TextEditingController();
  bool _filled = false;
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _set(int? paisa) async {
    final l = AppLocalizations.of(context);
    setState(() => _saving = true);
    try {
      await ref
          .read(kharchaRepositoryProvider)
          .setBudget(widget.spaceId, paisa);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.saved)));
      context.pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.errorGeneric)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final space = ref
        .watch(mySpacesProvider)
        .value
        ?.where((s) => s.id == widget.spaceId)
        .firstOrNull;
    final manager =
        space != null &&
        (space.myRole == MemberRole.owner ||
            space.myRole == MemberRole.manager);
    final month = monthOf(DateTime.now());
    final load = ref.watch(kharchaMonthProvider((widget.spaceId, month)));

    return Scaffold(
      appBar: AppBar(title: Text(l.kharchaSettings)),
      body: load.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => LoadError(
          onRetry: () =>
              ref.invalidate(kharchaMonthProvider((widget.spaceId, month))),
        ),
        data: (s) {
          if (!_filled) {
            _filled = true;
            final b = s.budgetPaisa ?? 10000000;
            _amount.text = '${b ~/ 100}';
          }
          final paisa = (int.tryParse(_amount.text) ?? 0) * 100;
          if (space?.businessEnabled == true) {
            return Padding(
              padding: const EdgeInsets.all(Tokens.s5),
              child: Text(l.kharchaNotForBusiness, style: text.bodyLarge),
            );
          }
          if (!manager) {
            return Padding(
              padding: const EdgeInsets.all(Tokens.s5),
              child: Text(l.kharchaManagersOnly, style: text.bodyLarge),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(Tokens.s4),
            children: [
              TextField(
                key: const Key('budget-amount'),
                controller: _amount,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(9),
                ],
                onChanged: (_) => setState(() {}),
                style: text.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontFamily: 'Roboto',
                ),
                decoration: InputDecoration(
                  labelText: l.kharchaBudgetAmount,
                  prefixText: 'Rs ',
                  helperText: paisa > 0 ? 'Rs ${Money.format(paisa)}' : null,
                ),
              ),
              const SizedBox(height: Tokens.s3),
              Text(l.kharchaBudgetHelp, style: text.bodyMedium),
              const SizedBox(height: Tokens.s5),
              FilledButton(
                key: const Key('budget-save'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: paisa > 0 && !_saving ? () => _set(paisa) : null,
                child: Text(l.save),
              ),
              const SizedBox(height: Tokens.s6),
              Text(l.kharchaTypesTitle, style: text.titleMedium),
              const SizedBox(height: Tokens.s1),
              Text(l.kharchaTypesHelp, style: text.bodySmall),
              const SizedBox(height: Tokens.s3),
              _TypesEditor(spaceId: widget.spaceId),
              if (s.budgetPaisa != null) ...[
                const SizedBox(height: Tokens.s6),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Tokens.give,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: _saving ? null : () => _set(null),
                  icon: const Icon(Icons.power_settings_new),
                  label: Text(l.kharchaTurnOff),
                ),
                const SizedBox(height: Tokens.s2),
                Text(l.kharchaTurnOffHelp, style: text.bodySmall),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _TypesEditor extends ConsumerWidget {
  const _TypesEditor({required this.spaceId});
  final String spaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final load = ref.watch(kharchaKindsProvider(spaceId));
    return load.when(
      loading: () => const LinearProgressIndicator(),
      error: (_, _) => TextButton.icon(
        icon: const Icon(Icons.refresh),
        label: Text(l.retry),
        onPressed: () => ref.invalidate(kharchaKindsProvider(spaceId)),
      ),
      data: (list) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (list.isEmpty) ...[
            KindPresetPicker(spaceId: spaceId),
            const SizedBox(height: Tokens.s3),
          ],
          Wrap(
            spacing: Tokens.s2,
            runSpacing: Tokens.s2,
            children: [
              for (final k in list)
                InputChip(
                  key: Key('type-${k.name}'),
                  label: Text(kindLabel(l, k.name)),
                  onPressed: () => manageKind(context, ref, k),
                ),
              ActionChip(
                key: const Key('type-new'),
                avatar: const Icon(Icons.add, size: 18),
                label: Text(l.kharchaNewType),
                onPressed: () => addKind(context, ref, spaceId),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
