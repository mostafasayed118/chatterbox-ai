import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/message_bubble.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/message_direction.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('messageTextDirection', () {
    test('follows the first strongly directional character', () {
      expect(
        messageTextDirection('مرحبا', TextDirection.ltr),
        TextDirection.rtl,
      );
      expect(
        messageTextDirection('Hello', TextDirection.rtl),
        TextDirection.ltr,
      );
      expect(
        messageTextDirection('## Heading\nمرحبا', TextDirection.rtl),
        TextDirection.ltr,
      );
      expect(
        messageTextDirection('```dart\nfinal x = 1;\n```', TextDirection.rtl),
        TextDirection.ltr,
      );
    });

    test('skips punctuation, digits and emoji before the first letter', () {
      expect(
        messageTextDirection('  "Hello!"', TextDirection.rtl),
        TextDirection.ltr,
      );
      expect(
        messageTextDirection('123 🙂 مرحبا', TextDirection.ltr),
        TextDirection.rtl,
      );
    });

    test('keeps the ambient direction when there is no strong character', () {
      expect(
        messageTextDirection('123 !!! 🙂', TextDirection.ltr),
        TextDirection.ltr,
      );
      expect(
        messageTextDirection('123 !!! 🙂', TextDirection.rtl),
        TextDirection.rtl,
      );
    });
  });

  Future<void> pumpBubble(
    WidgetTester tester,
    Message message, {
    required Locale locale,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        theme: lightModeTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: MessageBubble(message: message)),
      ),
    );
  }

  testWidgets('an English message stays LTR inside an Arabic screen', (
    WidgetTester tester,
  ) async {
    await pumpBubble(
      tester,
      const Message(
        text: 'Explain how photosynthesis works.',
        role: MessageRole.user,
      ),
      locale: const Locale('ar'),
    );

    final Finder text = find.text('Explain how photosynthesis works.');
    expect(text, findsOneWidget);
    expect(Directionality.of(tester.element(text)), TextDirection.ltr);
  });

  testWidgets('an Arabic message stays RTL inside an English screen', (
    WidgetTester tester,
  ) async {
    await pumpBubble(
      tester,
      const Message(text: 'اشرح التمثيل الضوئي.', role: MessageRole.assistant),
      locale: const Locale('en'),
    );

    final Finder markdown = find.textContaining('اشرح التمثيل الضوئي');
    expect(markdown, findsOneWidget);
    expect(Directionality.of(tester.element(markdown)), TextDirection.rtl);
  });

  testWidgets('a short English answer hugs the left of its bubble in Arabic', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(393, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpBubble(
      tester,
      const Message(text: 'Hi!', role: MessageRole.assistant),
      locale: const Locale('ar'),
    );

    final Rect bubble = tester.getRect(
      find
          .ancestor(
            of: find.byType(MarkdownBody),
            matching: find.byType(Container),
          )
          .first,
    );
    final Rect text = tester.getRect(find.byType(SelectableText));
    expect(text.left, greaterThan(bubble.left));
    expect(
      text.left - bubble.left,
      lessThan(bubble.width / 2),
      reason: 'English content starts at the left even in an RTL screen',
    );
  });

  testWidgets('a short Arabic answer hugs the right of its bubble in English', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(393, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpBubble(
      tester,
      const Message(text: 'مرحبا', role: MessageRole.assistant),
      locale: const Locale('en'),
    );

    final Rect bubble = tester.getRect(
      find
          .ancestor(
            of: find.byType(MarkdownBody),
            matching: find.byType(Container),
          )
          .first,
    );
    final Rect text = tester.getRect(find.byType(SelectableText));
    expect(text.right, lessThan(bubble.right));
    expect(
      bubble.right - text.right,
      lessThan(bubble.width / 2),
      reason: 'Arabic content starts at the right even in an LTR screen',
    );
  });
}
