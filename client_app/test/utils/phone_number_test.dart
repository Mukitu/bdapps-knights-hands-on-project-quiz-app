import 'package:flutter_test/flutter_test.dart';
import 'package:quiz_app/utils/phone_number.dart';

void main() {
  group('normalizeTo880', () {
    test('handles +880 11XXXXXXXX', () {
      expect(normalizeTo880('+8801812345678'), '8801812345678');
      expect(normalizeTo880('+8801612345678'), '8801612345678');
    });
    test('handles bare 880 11XXXXXXXX', () {
      expect(normalizeTo880('8801812345678'), '8801812345678');
      expect(normalizeTo880('8801612345678'), '8801612345678');
    });
    test('handles 0XX... local 11-digit', () {
      expect(normalizeTo880('01812345678'), '8801812345678');
      expect(normalizeTo880('01612345678'), '8801612345678');
    });
    test('handles 1XXXXXXXXX 10-digit', () {
      expect(normalizeTo880('1812345678'), '8801812345678');
      expect(normalizeTo880('1612345678'), '8801612345678');
    });
    test('rejects too-short input', () {
      expect(normalizeTo880(''), isNull);
      expect(normalizeTo880('1'), isNull);
      expect(normalizeTo880('12345'), isNull);
    });
    test('rejects too-long or 880-prefixed wrong length', () {
      expect(normalizeTo880('88018123456'), isNull);
      expect(normalizeTo880('88018123456789012'), isNull);
    });
    test('strips non-digits safely', () {
      expect(normalizeTo880('+880 18-1234-5678'), '8801812345678');
      expect(normalizeTo880('  01 81 2345 678  '), '8801812345678');
    });
  });

  group('stripToUiDigits', () {
    test('returns empty for empty input', () {
      expect(stripToUiDigits(''), '');
    });
    test('01XXXXXXXXX → 1XXXXXXXXX', () {
      expect(stripToUiDigits('01812345678'), '1812345678');
    });
    test('880XXXXXXXXXX → 1XXXXXXXXX', () {
      expect(stripToUiDigits('8801812345678'), '1812345678');
    });
    test('+880XXXXXXXXX → 1XXXXXXXXX', () {
      expect(stripToUiDigits('+8801812345678'), '1812345678');
    });
    test('already 10-digit stays 10-digit', () {
      expect(stripToUiDigits('1812345678'), '1812345678');
    });
    test('oversized → trailing 10', () {
      expect(stripToUiDigits('99991812345678'), '1812345678');
    });
    test('garbage returns the digits verbatim, no throw', () {
      expect(stripToUiDigits('???'), '');
      expect(stripToUiDigits('abc 12345 def'), '12345');
    });
  });

  group('formatForDisplay', () {
    test('renders +880 XXXXXXXXXX', () {
      expect(formatForDisplay('+8801812345678'), '+880 1812345678');
      expect(formatForDisplay('01812345678'), '+880 1812345678');
    });
    test('falls back safely on garbage', () {
      expect(formatForDisplay(''), 'Not set');
      expect(formatForDisplay('??'), 'Not set');
    });
  });

  group('isValidBdLocal10', () {
    test('valid 10-digit Robi/Airtel/GP/etc.', () {
      expect(isValidBdLocal10('1812345678'), isTrue);
      expect(isValidBdLocal10('1612345678'), isTrue);
      expect(isValidBdLocal10('1712345678'), isTrue);
      expect(isValidBdLocal10('1912345678'), isTrue);
    });
    test('rejects short, long, bad prefix', () {
      expect(isValidBdLocal10(''), isFalse);
      expect(isValidBdLocal10('123'), isFalse);
      expect(isValidBdLocal10('181234567'), isFalse); // 9
      expect(isValidBdLocal10('18123456789'), isFalse); // 11
      expect(
        isValidBdLocal10('1212345678'),
        isFalse,
      ); // leading 0 after 1 is invalid
      expect(isValidBdLocal10('1112345678'), isFalse); // 11X is not valid
    });
  });
}
