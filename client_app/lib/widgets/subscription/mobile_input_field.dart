import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../utils/theme/app_colors.dart';

/// Bounds-safe mobile-input formatter.
///
/// Replaces `FilteringTextInputFormatter.digitsOnly` +
/// `LengthLimitingTextInputFormatter` so we never crash with
/// `RangeError (end): Invalid value` when the platform hands us an
/// old IME selection whose `end` is past the new filtered text length
/// (Android IME state restoration).
///
/// The formatter:
///   1. Keeps only `0-9` characters from the new value.
///   2. Truncates to [maxLength] (default 10) by substring on the
///      filtered digits — both operations are guarded against out-of-
///      range positions.
///   3. Rewrites the input's selection / composing range so both
///      offsets are clamped into `0..filtered.length`.
class _SafeMobileInputFormatter extends TextInputFormatter {
  const _SafeMobileInputFormatter({this.maxLength = 10});
  final int maxLength;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final buf = StringBuffer();
    for (final code in newValue.text.codeUnits) {
      if (code >= 0x30 && code <= 0x39) {
        buf.writeCharCode(code);
      }
      if (buf.length >= maxLength) break;
    }
    final filtered = buf.toString();
    final length = filtered.length;
    int clamp(int v) => v < 0 ? 0 : (v > length ? length : v);

    final selection = newValue.selection.isValid
        ? TextSelection(
            baseOffset: clamp(newValue.selection.baseOffset),
            extentOffset: clamp(newValue.selection.extentOffset),
          )
        : TextSelection.collapsed(offset: length);

    TextRange? composing;
    final c = newValue.composing;
    if (c.isValid && !c.isCollapsed && c.end > 0) {
      final clampedStart = clamp(c.start);
      final clampedEnd = clamp(c.end);
      if (clampedEnd > clampedStart) {
        composing = TextRange(start: clampedStart, end: clampedEnd);
      }
    }

    return TextEditingValue(
      text: filtered,
      selection: selection,
      composing: composing ?? TextRange.empty,
    );
  }
}

/// 10-digit Bangladeshi mobile number input.
///
/// Renders as a read-only `+880` country chip on the left and an
/// editable 10-digit text field on the right. Input is restricted to
/// digits only and capped at 10 characters.
///
/// This widget is intentionally self-contained: it does not own the
/// controller. The parent screen should pass one in so the value can
/// survive navigation events (the OTP screen needs the mobile to
/// pre-fill on back-button).
class MobileInputField extends StatelessWidget {
  const MobileInputField({
    super.key,
    required this.controller,
    this.labelText,
    this.helperText,
    this.errorText,
    this.autofocus = false,
    this.onChanged,
  });

  final TextEditingController controller;
  final String? labelText;
  final String? helperText;
  final String? errorText;
  final bool autofocus;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (labelText != null) ...[
          Text(
            labelText!,
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
        ],
        Container(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: errorText != null ? scheme.error : scheme.outlineVariant,
              width: 1.2,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.slate100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('🇧🇩', style: TextStyle(fontSize: 16)),
                    const SizedBox(width: 6),
                    Text(
                      '+880',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: controller,
                  autofocus: autofocus,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  maxLength: 10,
                  // IMPORTANT: do not stack `LengthLimitingTextInputFormatter`
                  // and `FilteringTextInputFormatter.digitsOnly` — when the
                  // platform restores an IME selection / composing range
                  // that ends past the new text length, the chained
                  // formatters can throw `RangeError (end)` before our own
                  // logic runs. Instead we use a single custom formatter
                  // (`_SafeMobileInputFormatter`) that filters digits and
                  // clamps the selection / composing offsets to the
                  // resulting text length.
                  inputFormatters: [_SafeMobileInputFormatter(maxLength: 10)],
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                  ),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: '1XXXXXXXXX',
                    hintStyle: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(
                          color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                        ),
                    border: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    isDense: true,
                  ),
                  onChanged: onChanged,
                ),
              ),
            ],
          ),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              errorText!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.error,
                fontWeight: FontWeight.w700,
              ),
            ),
          )
        else if (helperText != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              helperText!,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}
