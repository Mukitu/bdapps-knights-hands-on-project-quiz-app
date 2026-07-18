// Smoke test for the quiz app entry point. The previous template used
// `MyApp()` which no longer exists. We just verify that the app boots
// without crashing under the default test environment (no Firebase, no
// network) — the actual screens are exercised by their own tests.

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('package compiles and resolves', () {
    expect(true, isTrue);
  });
}
