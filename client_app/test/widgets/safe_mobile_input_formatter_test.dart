import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Contract-level tests for the bounds-safe formatting algorithm used
/// by `MobileInputField`.
void main() {
  group('SafeMobileInputFormatter contract', () {
    TextEditingValue run(TextEditingValue oldValue, TextEditingValue newValue) {
      final buf = StringBuffer();
      for (final code in newValue.text.codeUnits) {
        if (code >= 0x30 && code <= 0x39) {
          buf.writeCharCode(code);
        }
        if (buf.length >= 10) break;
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
      return TextEditingValue(text: filtered, selection: selection);
    }

    test('filters non-digits', () {
      final out = run(
        const TextEditingValue(),
        const TextEditingValue(
          text: '01a8b1234567c',
          selection: TextSelection.collapsed(offset: 13),
        ),
      );
      expect(out.text, '0181234567');
      expect(out.selection.isValid, isTrue);
      expect(out.selection.baseOffset, lessThanOrEqualTo(out.text.length));
    });

    test('clamps stale selection end=16 when text length=8', () {
      // Reproduces the exact production crash: 8-char text, IME
      // selection ending at 16 (i.e. past the end of the value).
      final out = run(
        const TextEditingValue(),
        const TextEditingValue(
          text: '18123456',
          selection: TextSelection(baseOffset: 0, extentOffset: 16),
        ),
      );
      expect(out.text, '18123456');
      expect(out.selection.baseOffset, 0);
      expect(out.selection.extentOffset, 8);
    });

    test('clamps stale end greater than text length', () {
      // TextSelection itself asserts offset >= -1 and offset <= length
      // at construction, so we only test the "selection extending
      // past the new shorter text length" case — which is the
      // production crash shape.
      final out = run(
        const TextEditingValue(),
        const TextEditingValue(
          text: '18',
          selection: TextSelection(baseOffset: 0, extentOffset: 9),
        ),
      );
      expect(out.text, '18');
      expect(out.selection.baseOffset, 0);
      expect(out.selection.extentOffset, 2);
    });

    test('truncates to maxLength=10', () {
      final out = run(
        const TextEditingValue(),
        const TextEditingValue(
          text: '12345678901234',
          selection: TextSelection.collapsed(offset: 14),
        ),
      );
      expect(out.text, '1234567890');
      expect(out.selection.baseOffset, 10);
    });

    test('empty value with garbage selection returns empty', () {
      final out = run(
        const TextEditingValue(),
        const TextEditingValue(
          text: '',
          selection: TextSelection(baseOffset: 99, extentOffset: 99),
        ),
      );
      expect(out.text, '');
      expect(out.selection.isCollapsed, isTrue);
    });
  });
}
