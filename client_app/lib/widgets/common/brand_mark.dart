import 'package:flutter/material.dart';

import '../../utils/theme/app_colors.dart';

/// Brand mark — a stylized "Q" used as the app logo placeholder.
class BrandMark extends StatelessWidget {
  const BrandMark({
    super.key,
    this.size = 48,
    this.withBackground = true,
    this.label,
  });

  final double size;
  final bool withBackground;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final mark = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: AppColors.brandGradientBold,
        borderRadius: BorderRadius.circular(size * 0.32),
        boxShadow: withBackground
            ? [
                BoxShadow(
                  color: AppColors.emerald500.withValues(alpha: 0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      alignment: Alignment.center,
      child: Text(
        label ?? 'Q',
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.45,
          letterSpacing: -0.5,
        ),
      ),
    );

    if (!withBackground) return mark;
    return mark;
  }
}

/// A full brand wordmark (icon + text).
class BrandWordmark extends StatelessWidget {
  const BrandWordmark({
    super.key,
    this.fontSize = 22,
    this.iconSize = 36,
    this.color,
  });

  final double fontSize;
  final double iconSize;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BrandMark(size: iconSize, withBackground: true),
        const SizedBox(width: 10),
        Text(
          'Quiz_App',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: fontSize,
            color: color ?? Theme.of(context).colorScheme.onSurface,
            letterSpacing: -0.5,
          ),
        ),
      ],
    );
  }
}
