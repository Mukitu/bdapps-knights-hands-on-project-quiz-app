import 'package:flutter/material.dart';

import '../../utils/theme/app_colors.dart';
import '../../utils/theme/app_motion.dart';

/// Primary CTA button with brand gradient and press animation.
class GradientButton extends StatefulWidget {
  const GradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.gradient,
    this.isLoading = false,
    this.fullWidth = true,
    this.padding = const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Gradient? gradient;
  final bool isLoading;
  final bool fullWidth;
  final EdgeInsetsGeometry padding;

  @override
  State<GradientButton> createState() => _GradientButtonState();
}

class _GradientButtonState extends State<GradientButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final disabled = widget.onPressed == null || widget.isLoading;
    return AnimatedScale(
      scale: _down ? 0.97 : 1.0,
      duration: AppMotion.fast,
      curve: AppMotion.standard,
      child: AnimatedOpacity(
        opacity: disabled ? 0.7 : 1,
        duration: AppMotion.fast,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            onTap: disabled ? null : widget.onPressed,
            borderRadius: BorderRadius.circular(18),
            onTapDown: (_) => setState(() => _down = true),
            onTapUp: (_) => setState(() => _down = false),
            onTapCancel: () => setState(() => _down = false),
            child: Ink(
              decoration: BoxDecoration(
                gradient: widget.gradient ?? AppColors.brandGradientBold,
                borderRadius: BorderRadius.circular(18),
                boxShadow: disabled
                    ? null
                    : [
                        BoxShadow(
                          color: AppColors.emerald500.withValues(alpha: 0.30),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
              ),
              padding: widget.padding,
              child: SizedBox(
                width: widget.fullWidth ? double.infinity : null,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.isLoading)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          valueColor: AlwaysStoppedAnimation(Colors.white),
                        ),
                      )
                    else ...[
                      if (widget.icon != null) ...[
                        Icon(widget.icon, color: Colors.white, size: 20),
                        const SizedBox(width: 10),
                      ],
                      Text(
                        widget.label,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: Colors.white,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
