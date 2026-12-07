import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Gradient band with the app mark, used at the top of sign in and lock.
/// With no [icon] it shows the Rozbook logo, which pops in once.
class BrandHeader extends StatelessWidget {
  const BrandHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.gradient = Tokens.heroGradient,
    this.icon,
  });

  final String title;
  final String? subtitle;
  final Gradient gradient;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        Tokens.s5,
        Tokens.s6,
        Tokens.s5,
        Tokens.s6,
      ),
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(Tokens.radiusLarge + 8),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon == null)
            TweenAnimationBuilder<double>(
              key: const Key('brand-logo'),
              tween: Tween(begin: 0.5, end: 1),
              duration: const Duration(milliseconds: 700),
              curve: Curves.elasticOut,
              builder: (context, v, child) =>
                  Transform.scale(scale: v, child: child),
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x40000000),
                      blurRadius: 12,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.asset(
                    'assets/brand/rozbook_icon.png',
                    width: 72,
                    height: 72,
                  ),
                ),
              ),
            )
          else
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white.withValues(alpha: 0.5)),
              ),
              child: Icon(icon, color: Colors.white, size: 36),
            ),
          const SizedBox(height: Tokens.s4),
          Text(
            title,
            style: text.headlineMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: Tokens.s1),
            Text(
              subtitle!,
              style: text.bodyLarge?.copyWith(
                color: Colors.white.withValues(alpha: 0.9),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
