import 'package:flutter_test/flutter_test.dart';
import 'package:quiz_app/utils/idempotency.dart';

void main() {
  test('IdempotencyKey.generate returns well-formed UUID', () {
    final k = IdempotencyKey.generate();
    expect(k, startsWith('IdempotencyKey:'));
    final raw = k.substring('IdempotencyKey:'.length);
    expect(
      RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
      ).hasMatch(raw),
      isTrue,
    );
  });

  test('IdempotencyKey.raw returns the bare UUID', () {
    final raw = IdempotencyKey.raw();
    expect(
      RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
      ).hasMatch(raw),
      isTrue,
    );
  });

  test('IdempotencyKey generates unique values across calls', () {
    final set = <String>{};
    for (var i = 0; i < 50; i++) {
      set.add(IdempotencyKey.generate());
    }
    expect(set.length, 50);
  });
}
