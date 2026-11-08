import 'dart:math' as math;

import 'package:chat_ai_app/core/presentation/layout/app_layout.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/composer.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/message_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/home_harness.dart';

/// The widths the reading column must survive, from the narrowest supported
/// phone to a desktop window, plus one landscape phone.
const List<Size> _surfaces = <Size>[
  Size(320, 640),
  Size(360, 640),
  Size(411, 800),
  Size(600, 900),
  Size(768, 1024),
  Size(1024, 900),
  Size(1280, 900),
  Size(780, 360),
];

const List<double> _scales = <double>[1, 2];
const List<Locale> _locales = <Locale>[Locale('en'), Locale('ar')];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the chat column follows every surface size', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final Size size in _surfaces) {
      for (final double scale in _scales) {
        for (final Locale locale in _locales) {
          final String cell =
              '${size.width.round()}x${size.height.round()} '
              '(text scale $scale, ${locale.languageCode})';

          await pumpHomeScreen(
            tester,
            size: size,
            textScaler: scale,
            locale: locale,
          );
          // The riverpod scheduler fires its refresh on a zero-duration timer.
          await tester.pump(const Duration(milliseconds: 1));
          await tester.pump();

          expect(
            tester.takeException(),
            isNull,
            reason: 'the chat overflows at $cell',
          );

          // Past the two-pane breakpoint the transcript lives in the chat
          // pane, so the cap and centering are relative to that pane.
          final bool split = size.width >= AppBreakpoints.medium;
          if (split) {
            expect(
              find.byKey(const Key('conversations-pane')),
              findsOneWidget,
              reason: 'the list pane must exist at $cell',
            );
          }
          final Rect pane =
              split
                  ? tester.getRect(find.byKey(const Key('chat-pane')))
                  : Offset.zero & size;
          final double expected = math.min(pane.width, AppContentWidth.chat);
          final double columnLeft = pane.left + (pane.width - expected) / 2;

          final Rect transcript = tester.getRect(find.byType(MessageList));
          expect(
            transcript.width,
            expected,
            reason: 'the transcript must be capped and not stretched at $cell',
          );
          expect(
            transcript.left,
            columnLeft,
            reason: 'the transcript must be centered at $cell',
          );

          final Rect composer = tester.getRect(find.byType(Composer));
          expect(
            composer.width,
            expected,
            reason: 'the composer must share the transcript column at $cell',
          );
          expect(
            composer.left,
            columnLeft,
            reason: 'the composer must be centered at $cell',
          );
        }
      }
    }
  });

  testWidgets('the content caps are ordered so a wider surface never shrinks', (
    WidgetTester tester,
  ) async {
    expect(AppContentWidth.form, lessThan(AppContentWidth.sheet));
    expect(AppContentWidth.sheet, lessThanOrEqualTo(AppContentWidth.settings));
    expect(AppContentWidth.settings, lessThan(AppContentWidth.list));
    expect(AppContentWidth.list, lessThan(AppContentWidth.chat));
    expect(AppContentWidth.chat, lessThanOrEqualTo(AppBreakpoints.medium));
  });
}
