import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../utils/theme/app_colors.dart';

/// A 6-box OTP input.
///
/// Each box holds exactly one digit. The widget owns its own
/// [TextEditingController]s and focus nodes so the parent doesn't
/// have to manage focus chains. Behaviours:
///
///   * Tapping a box focuses it; typing a digit auto-advances to the
///     next box; backspace at an empty box jumps to the previous box
///     and clears it.
///   * Pasting a 6-digit string distributes the digits into all boxes
///     and focuses the last one.
///   * Calling [clear] (via the parent's key) clears all boxes and
///     refocuses box 0.
///   * When [error] is true, the border turns red and the field
///     shakes.
class OtpInputField extends StatefulWidget {
  const OtpInputField({
    super.key,
    required this.length,
    required this.onCompleted,
    this.autofocus = true,
    this.error = false,
  });

  final int length;
  final bool autofocus;
  final bool error;
  final ValueChanged<String> onCompleted;

  @override
  State<OtpInputField> createState() => OtpInputFieldState();
}

class OtpInputFieldState extends State<OtpInputField> {
  late final List<TextEditingController> _controllers;
  late final List<FocusNode> _focusNodes;

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(widget.length, (_) => TextEditingController());
    _focusNodes = List.generate(widget.length, (_) => FocusNode());
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  /// Public API: reset all boxes and refocus the first one. Called
  /// from the parent after a failed verification attempt.
  void clear() {
    for (final c in _controllers) {
      c.clear();
    }
    if (_focusNodes.isNotEmpty) {
      _focusNodes.first.requestFocus();
    }
    setState(() {});
  }

  String get currentValue {
    final buf = StringBuffer();
    for (final c in _controllers) {
      buf.write(c.text);
    }
    return buf.toString();
  }

  void _onChanged(int index, String value) {
    if (value.length > 1) {
      // The OS handed us a multi-character paste / IME commit. Distribute
      // the digits across the remaining boxes.
      final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
      // Defensive: empty paste / non-digit paste must never index into
      // a non-existent rune. The previous implementation read `digits[0]`
      // unconditionally, which crashed when `digits` was empty.
      if (digits.isEmpty) {
        if (index >= 0 && index < widget.length) {
          _controllers[index].text = '';
          _focusNodes[index].requestFocus();
        }
        _maybeComplete();
        return;
      }
      var cursor = index;
      for (var i = 0; i < digits.length && cursor < widget.length; i++) {
        final ch = digits[i];
        if (ch.codeUnitAt(0) < 0x30 || ch.codeUnitAt(0) > 0x39) continue;
        _controllers[cursor].text = ch;
        cursor++;
      }
      // Drop any leftover characters in the originating box.
      if (index >= 0 && index < widget.length) {
        _controllers[index].text = digits[0];
      }
      // Move focus to the last filled box.
      final lastFilled = cursor - 1;
      if (lastFilled >= 0 && lastFilled < widget.length) {
        _focusNodes[lastFilled].requestFocus();
      } else if (index >= 0 && index < widget.length) {
        _focusNodes[index].requestFocus();
      }
      _maybeComplete();
      return;
    }

    if (value.isNotEmpty && index < widget.length - 1 && index >= 0) {
      _focusNodes[index + 1].requestFocus();
    }
    _maybeComplete();
  }

  void _onBackspace(int index) {
    if (index <= 0) return;
    if (index < widget.length && _controllers[index].text.isEmpty) {
      _controllers[index - 1].clear();
      _focusNodes[index - 1].requestFocus();
    }
  }

  void _maybeComplete() {
    final joined = currentValue;
    if (joined.length == widget.length) {
      widget.onCompleted(joined);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final borderColor = widget.error ? scheme.error : scheme.outline;
    final focusedBorderColor = widget.error ? scheme.error : scheme.primary;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: List.generate(widget.length, (index) {
        return SizedBox(
          width: 48,
          height: 56,
          child: Focus(
            onKeyEvent: (node, event) {
              if (event is KeyDownEvent &&
                  event.logicalKey == LogicalKeyboardKey.backspace) {
                _onBackspace(index);
              }
              return KeyEventResult.ignored;
            },
            child: TextField(
              controller: _controllers[index],
              focusNode: _focusNodes[index],
              autofocus: widget.autofocus && index == 0,
              textAlign: TextAlign.center,
              textAlignVertical: TextAlignVertical.center,
              keyboardType: TextInputType.number,
              maxLength: 1,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: scheme.onSurface,
                fontSize: 22,
              ),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                counterText: '',
                isDense: true,
                contentPadding: EdgeInsets.zero,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: borderColor, width: 1.6),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: focusedBorderColor, width: 2.0),
                ),
                filled: true,
                fillColor: widget.error
                    ? scheme.error.withValues(alpha: 0.04)
                    : AppColors.white,
              ),
              onChanged: (value) => _onChanged(index, value),
              onSubmitted: (_) => _maybeComplete(),
            ),
          ),
        );
      }),
    );
  }
}
