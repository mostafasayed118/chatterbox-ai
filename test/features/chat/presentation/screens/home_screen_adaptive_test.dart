import 'package:chat_ai_app/core/presentation/layout/app_layout.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/composer.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/message_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/home_harness.dart';

void main() {
  testWidgets('the chat column is capped and centered on a tablet', (
    WidgetTester tester,
  ) async {
    await pumpHomeScreen(tester, size: const Size(1280, 900));

    final Rect pane = tester.getRect(find.byKey(const Key('chat-pane')));
    final Rect transcript = tester.getRect(find.byType(MessageList));
    expect(transcript.width, AppContentWidth.chat);
    expect(
      transcript.left,
      pane.left + (pane.width - AppContentWidth.chat) / 2,
    );
    expect(
      transcript.left,
      greaterThan(pane.left),
      reason: 'a capped column must leave a gutter inside the chat pane',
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
    await pumpHomeScreen(tester, size: const Size(1280, 900));

    final Rect pane = tester.getRect(find.byKey(const Key('chat-pane')));
    final Rect composer = tester.getRect(find.byType(Composer));
    final double columnLeft =
        pane.left + (pane.width - AppContentWidth.chat) / 2;
    expect(composer.width, AppContentWidth.chat);
    expect(composer.left, columnLeft);
    expect(composer.right, lessThanOrEqualTo(pane.right));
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
