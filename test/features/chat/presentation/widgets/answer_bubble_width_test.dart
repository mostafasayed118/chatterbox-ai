import 'package:chat_ai_app/features/chat/presentation/widgets/answer_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpFrame(WidgetTester tester, {required double width}) async {
    tester.view.physicalSize = Size(width, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AnswerBubbleFrame(
            outgoing: false,
            background: Color(0xFFEEEEEE),
            child: SizedBox(
              key: ValueKey<String>('content'),
              width: double.infinity,
              height: 20,
            ),
          ),
        ),
      ),
    );
  }

  double bubbleWidth(WidgetTester tester) {
    return tester
        .getSize(
          find
              .ancestor(
                of: find.byKey(const ValueKey<String>('content')),
                matching: find.byType(DecoratedBox),
              )
              .first,
        )
        .width;
  }

  testWidgets('a phone keeps the 320dp bubble', (WidgetTester tester) async {
    await pumpFrame(tester, width: 360);

    expect(bubbleWidth(tester), 320);
  });

  testWidgets('a tablet grows the bubble to 520dp', (
    WidgetTester tester,
  ) async {
    await pumpFrame(tester, width: 900);

    expect(bubbleWidth(tester), 520);
  });

  testWidgets('the narrowest supported phone keeps the bubble inside it', (
    WidgetTester tester,
  ) async {
    await pumpFrame(tester, width: 320);

    expect(bubbleWidth(tester), 296);
    expect(
      tester.getSize(find.byType(AnswerBubbleFrame)).width,
      lessThanOrEqualTo(320),
      reason: 'the bubble and its 12dp gutters must fit the viewport',
    );
  });
}
