import 'package:chat_ai_app/core/presentation/layout/app_layout.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/message_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/home_harness.dart';

void main() {
  testWidgets('the chat column is capped and centered on a tablet', (
    WidgetTester tester,
  ) async {
    await pumpHomeScreen(tester, size: const Size(1024, 900));

    final Rect transcript = tester.getRect(find.byType(MessageList));
    expect(transcript.width, AppContentWidth.chat);
    expect(transcript.left, (1024 - AppContentWidth.chat) / 2);
    expect(
      transcript.left,
      greaterThan(0),
      reason: 'a capped column must leave a gutter on both sides',
    );
  });

  testWidgets('the chat column stays full width on a phone', (
    WidgetTester tester,
  ) async {
    await pumpHomeScreen(tester, size: const Size(360, 780));

    final Rect transcript = tester.getRect(find.byType(MessageList));
    expect(transcript.width, 360);
    expect(transcript.left, 0);
  });

  testWidgets('the composer follows the same column as the transcript', (
    WidgetTester tester,
  ) async {
    await pumpHomeScreen(tester, size: const Size(1024, 900));

    final Rect field = tester.getRect(find.byType(TextField));
    const double columnLeft = (1024 - AppContentWidth.chat) / 2;
    expect(field.left, greaterThan(columnLeft));
    expect(field.right, lessThan(1024 - columnLeft));
  });

  testWidgets('a landscape phone has no overflow and keeps the column', (
    WidgetTester tester,
  ) async {
    await pumpHomeScreen(tester, size: const Size(780, 360));

    expect(tester.takeException(), isNull);
    final Rect transcript = tester.getRect(find.byType(MessageList));
    expect(transcript.width, 780);
    expect(transcript.left, 0);
  });
}
