import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mistake_bank/data/models/enums.dart';
import 'package:mistake_bank/views/widgets/box_progress.dart';
import 'package:mistake_bank/views/widgets/mistake_type_selector.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child)));

void main() {
  group('MistakeTypeSelector', () {
    testWidgets('shows every type and reports the chosen one', (tester) async {
      MistakeType? chosen;
      await tester.pumpWidget(_wrap(MistakeTypeSelector(onChanged: (t) => chosen = t)));

      for (final type in MistakeType.values) {
        expect(find.text(type.label), findsOneWidget);
      }
      await tester.tap(find.text('Concept'));
      await tester.pump();
      expect(chosen, MistakeType.concept);
    });

    testWidgets('shows the validation error until a type is picked', (tester) async {
      final formKey = GlobalKey<FormState>();
      await tester.pumpWidget(_wrap(Form(
        key: formKey,
        child: MistakeTypeSelector(validator: (v) => v == null ? 'Choose the type of mistake' : null),
      )));

      expect(formKey.currentState!.validate(), isFalse);
      await tester.pump();
      expect(find.text('Choose the type of mistake'), findsOneWidget);

      await tester.tap(find.text('Time'));
      expect(formKey.currentState!.validate(), isTrue);
      await tester.pump();
      expect(find.text('Choose the type of mistake'), findsNothing);
    });
  });

  group('BoxProgress', () {
    testWidgets('labels the current box and mastered state', (tester) async {
      await tester.pumpWidget(_wrap(const BoxProgress(box: 2, showLabel: true)));
      expect(find.text('Box 3 of 6'), findsOneWidget);

      await tester.pumpWidget(_wrap(const BoxProgress(box: 5, mastered: true, showLabel: true)));
      expect(find.text('Mastered'), findsOneWidget);
    });
  });
}
