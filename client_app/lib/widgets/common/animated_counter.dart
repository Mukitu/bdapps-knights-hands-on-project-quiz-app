import 'package:flutter/material.dart';

import '../../utils/theme/app_motion.dart';

/// Animates from zero to a target integer.
class AnimatedCounter extends StatelessWidget {
  const AnimatedCounter({
    super.key,
    required this.target,
    this.duration = const Duration(milliseconds: 1100),
    this.style,
    this.suffix = '',
    this.prefix = '',
  });

  final int target;
  final Duration duration;
  final TextStyle? style;
  final String suffix;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: target.toDouble()),
      duration: duration,
      curve: AppMotion.standard,
      builder: (context, value, _) {
        return Text('$prefix${value.round()}$suffix', style: style);
      },
    );
  }
}

/// Animates a double (e.g., percent).
class AnimatedDouble extends StatelessWidget {
  const AnimatedDouble({
    super.key,
    required this.target,
    required this.formatter,
    this.duration = const Duration(milliseconds: 1100),
    this.style,
  });

  final double target;
  final String Function(double) formatter;
  final Duration duration;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: target),
      duration: duration,
      curve: AppMotion.standard,
      builder: (context, value, _) => Text(formatter(value), style: style),
    );
  }
}
