import 'package:anti_procrastination/ui/widgets/dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> open(WidgetTester tester, List<String?> out,
      {String initial = 'Old name'}) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async => out.add(await promptText(context,
                  title: 'Rename task', initial: initial)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('saving returns the edited text and does not crash',
      (tester) async {
    final out = <String?>[];
    await open(tester, out);
    expect(find.text('Old name'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '  New name ');
    await tester.tap(find.text('Save'));
    await tester.pump(); // dialog still animating closed
    await tester.pumpAndSettle();
    expect(out, ['New name']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancel returns null and does not crash', (tester) async {
    final out = <String?>[];
    await open(tester, out);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(out, [null]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an empty name returns null', (tester) async {
    final out = <String?>[];
    await open(tester, out);
    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(out, [null]);
  });

  testWidgets('pressing done on the keyboard saves', (tester) async {
    final out = <String?>[];
    await open(tester, out);
    await tester.enterText(find.byType(TextField), 'Via keyboard');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(out, ['Via keyboard']);
    expect(tester.takeException(), isNull);
  });
}
