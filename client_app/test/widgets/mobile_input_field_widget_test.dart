import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quiz_app/widgets/subscription/mobile_input_field.dart';

void main() {
  testWidgets('MobileInputField mounts with empty controller', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MobileInputField(controller: controller)),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(controller.text, '');
  });

  testWidgets(
    'MobileInputField strips non-digit paste and limits to 10 digits',
    (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MobileInputField(controller: controller)),
        ),
      );

      await tester.enterText(find.byType(TextField), '01abc81234567890');
      await tester.pump();
      expect(controller.text, '0181234567');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('MobileInputField handles 8-digit edit without RangeError', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MobileInputField(controller: controller)),
      ),
    );

    await tester.enterText(find.byType(TextField), '18123456');
    await tester.pump();
    expect(controller.text, '18123456');
    expect(tester.takeException(), isNull);
  });
}
