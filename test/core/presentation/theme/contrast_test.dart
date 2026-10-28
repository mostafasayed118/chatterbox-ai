import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/message_bubble.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/contrast.dart';
import '../../../helpers/l10n.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const ChatPalette light = ChatPalette.light();
  const ChatPalette dark = ChatPalette.dark();

  group('WCAG AA text contrast', () {
    test('light theme', () {
      final scaffold = lightModeTheme.scaffoldBackgroundColor;
      final appBarBackground =
          lightModeTheme.appBarTheme.backgroundColor ?? scaffold;

      expectReadable(
        'onInputSurface/inputSurface',
        light.onInputSurface,
        light.inputSurface,
      );
      expectReadable(
        'onInputSurfaceMuted/inputSurface',
        light.onInputSurfaceMuted,
        light.inputSurface,
      );
      expectReadable(
        'onUserBubble/userBubble',
        light.onUserBubble,
        light.userBubble,
      );
      expectReadable(
        'onAssistantBubble/assistantBubble',
        light.onAssistantBubble,
        light.assistantBubble,
      );
      expectReadable(
        'truncated label (onAssistantBubbleMuted/assistantBubble)',
        compositeOver(light.onAssistantBubbleMuted, light.assistantBubble),
        light.assistantBubble,
      );
      expectReadable(
        'image placeholder (onAssistantBubbleMuted/assistantBubble)',
        compositeOver(light.onAssistantBubbleMuted, light.assistantBubble),
        light.assistantBubble,
      );
      expectReadable(
        'reasoning label (onReasoningSurfaceMuted/reasoningSurface)',
        compositeOver(light.onReasoningSurfaceMuted, light.reasoningSurface),
        light.reasoningSurface,
      );
      expectReadable(
        'onErrorSurface/errorSurface',
        light.onErrorSurface,
        compositeOver(light.errorSurface, scaffold),
      );
      expectReadable('online/appBar', light.online, appBarBackground);
      expectReadable('offline/appBar', light.offline, appBarBackground);

      final hint = lightModeTheme.inputDecorationTheme;
      expectReadable(
        'input hint/fill',
        hint.hintStyle!.color!,
        hint.fillColor!,
      );
    });

    test('dark theme', () {
      final scaffold = darkModeTheme.scaffoldBackgroundColor;
      final appBarBackground =
          darkModeTheme.appBarTheme.backgroundColor ?? scaffold;

      expectReadable(
        'onInputSurface/inputSurface',
        dark.onInputSurface,
        dark.inputSurface,
      );
      expectReadable(
        'onInputSurfaceMuted/inputSurface',
        dark.onInputSurfaceMuted,
        dark.inputSurface,
      );
      expectReadable(
        'onUserBubble/userBubble',
        dark.onUserBubble,
        dark.userBubble,
      );
      expectReadable(
        'onAssistantBubble/assistantBubble',
        dark.onAssistantBubble,
        dark.assistantBubble,
      );
      expectReadable(
        'truncated label (onAssistantBubbleMuted/assistantBubble)',
        compositeOver(dark.onAssistantBubbleMuted, dark.assistantBubble),
        dark.assistantBubble,
      );
      expectReadable(
        'image placeholder (onAssistantBubbleMuted/assistantBubble)',
        compositeOver(dark.onAssistantBubbleMuted, dark.assistantBubble),
        dark.assistantBubble,
      );
      expectReadable(
        'reasoning label (onReasoningSurfaceMuted/reasoningSurface)',
        compositeOver(dark.onReasoningSurfaceMuted, dark.reasoningSurface),
        dark.reasoningSurface,
      );
      expectReadable(
        'onErrorSurface/errorSurface',
        dark.onErrorSurface,
        compositeOver(dark.errorSurface, scaffold),
      );
      expectReadable('online/appBar', dark.online, appBarBackground);
      expectReadable('offline/appBar', dark.offline, appBarBackground);

      final hint = darkModeTheme.inputDecorationTheme;
      expectReadable(
        'input hint/fill',
        hint.hintStyle!.color!,
        hint.fillColor!,
      );
    });
  });

  testWidgets('the muted labels draw the tested tokens', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: lightModeTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: Column(
            children: <Widget>[
              MessageBubble(
                message: Message(
                  text: 'answer',
                  role: MessageRole.assistant,
                  reasoning: 'why',
                  truncated: true,
                ),
                isLastAssistant: true,
              ),
              MessageBubble(
                message: Message(
                  text: '![](https://example.com/fox.png)',
                  role: MessageRole.assistant,
                ),
                isLastAssistant: true,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Color colorOf(String label) =>
        tester.widget<Text>(find.text(label)).style!.color!;

    expect(colorOf(enL10n.thinking), light.onReasoningSurfaceMuted);
    expect(colorOf(enL10n.answerTruncated), light.onAssistantBubbleMuted);
    expect(colorOf(enL10n.imageNotShown), light.onAssistantBubbleMuted);
  });
}
