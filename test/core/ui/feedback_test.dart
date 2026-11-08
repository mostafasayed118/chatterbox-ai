import 'package:chat_ai_app/core/ui/feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a toast is floating and times itself out', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder:
                (BuildContext context) => TextButton(
                  onPressed: () => showToast(context, 'saved'),
                  child: const Text('show'),
                ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('show'));
    await tester.pump();

    final SnackBar snack = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snack.behavior, SnackBarBehavior.floating);
    expect(snack.duration, kToastDuration);
    expect(find.text('saved'), findsOneWidget);
  });

  testWidgets('a second toast replaces the first instead of queueing', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder:
                (BuildContext context) => Column(
                  children: <Widget>[
                    TextButton(
                      onPressed: () => showToast(context, 'first'),
                      child: const Text('one'),
                    ),
                    TextButton(
                      onPressed: () => showToast(context, 'second'),
                      child: const Text('two'),
                    ),
                  ],
                ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('one'));
    await tester.pump();
    expect(find.text('first'), findsOneWidget);

    await tester.tap(find.text('two'));
    await tester.pumpAndSettle();

    expect(find.text('first'), findsNothing);
    expect(find.text('second'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });
}
