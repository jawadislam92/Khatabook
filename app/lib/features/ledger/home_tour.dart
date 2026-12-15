import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/settings/app_settings.dart';
import '../../core/theme/tokens.dart';
import '../../l10n/app_localizations.dart';

/// Saved once the first-run tour of the family home has been shown.
const homeTourDoneKey = 'home_tour_done';

bool homeTourDone(WidgetRef ref) =>
    ref.read(sharedPreferencesProvider).getBool(homeTourDoneKey) ?? false;

Future<void> markHomeTourDone(WidgetRef ref) =>
    ref.read(sharedPreferencesProvider).setBool(homeTourDoneKey, true);

/// One stop of the tour: the widget to light up and what to say about it.
class TourStep {
  const TourStep(this.target, this.text);
  final GlobalKey target;
  final String text;
}

/// Dims the screen, lights up one part at a time and explains it, with
/// Next and Skip. Steps whose widget is not on screen are left out.
Future<void> showHomeTour(BuildContext context, List<TourStep> steps) {
  final shown = [
    for (final s in steps)
      if (s.target.currentContext != null) s,
  ];
  if (shown.isEmpty) return Future.value();
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: false,
      pageBuilder: (_, _, _) => _HomeTour(steps: shown),
      transitionsBuilder: (_, a, _, child) =>
          FadeTransition(opacity: a, child: child),
    ),
  );
}

class _HomeTour extends StatefulWidget {
  const _HomeTour({required this.steps});
  final List<TourStep> steps;

  @override
  State<_HomeTour> createState() => _HomeTourState();
}

class _HomeTourState extends State<_HomeTour> {
  int _i = 0;
  Rect? _hole;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _show(0));
  }

  Future<void> _show(int i) async {
    final target = widget.steps[i].target.currentContext;
    if (target != null && target.mounted) {
      await Scrollable.ensureVisible(
        target,
        alignment: 0.3,
        duration: const Duration(milliseconds: 250),
      );
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted) return;
    final box =
        widget.steps[i].target.currentContext?.findRenderObject() as RenderBox?;
    setState(() {
      _i = i;
      _hole = box == null || !box.hasSize
          ? null
          : box.localToGlobal(Offset.zero) & box.size;
    });
  }

  void _next() {
    if (_i + 1 >= widget.steps.length) {
      Navigator.of(context).pop();
    } else {
      _show(_i + 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final size = MediaQuery.sizeOf(context);
    final hole = _hole?.inflate(6);
    final last = _i + 1 >= widget.steps.length;
    final below = hole == null || hole.center.dy < size.height / 2;

    final card = Material(
      key: const Key('tour-card'),
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(Tokens.radius),
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.all(Tokens.s4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.steps[_i].text, style: text.bodyLarge),
            const SizedBox(height: Tokens.s3),
            Row(
              children: [
                Text(
                  l.tourStepOf(_i + 1, widget.steps.length),
                  style: text.bodySmall,
                ),
                const Spacer(),
                if (!last)
                  TextButton(
                    key: const Key('tour-skip'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(64, 48),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l.tourSkip),
                  ),
                const SizedBox(width: Tokens.s2),
                FilledButton(
                  key: const Key('tour-next'),
                  // The theme makes buttons full width; not in this row.
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(96, 48),
                  ),
                  onPressed: _next,
                  child: Text(last ? l.tourDone : l.tourNext),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},
            child: CustomPaint(painter: _Dim(hole)),
          ),
        ),
        Positioned(
          left: Tokens.s4,
          right: Tokens.s4,
          top: below ? (hole?.bottom ?? size.height / 3) + Tokens.s3 : null,
          bottom: below ? null : size.height - hole.top + Tokens.s3,
          child: SafeArea(child: card),
        ),
      ],
    );
  }
}

class _Dim extends CustomPainter {
  _Dim(this.hole);
  final Rect? hole;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Path()..addRect(Offset.zero & size);
    final path = hole == null
        ? all
        : Path.combine(
            PathOperation.difference,
            all,
            Path()..addRRect(
              RRect.fromRectAndRadius(hole!, const Radius.circular(16)),
            ),
          );
    canvas.drawPath(path, Paint()..color = Colors.black.withValues(alpha: 0.6));
    if (hole != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(hole!, const Radius.circular(16)),
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_Dim old) => old.hole != hole;
}
