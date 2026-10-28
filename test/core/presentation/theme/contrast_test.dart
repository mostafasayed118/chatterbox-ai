import 'dart:math' as math;

import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/message_bubble.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/l10n.dart';

/// WCAG 2.x relative luminance of an sRGB channel.
double _linearize(double channel) {
  return channel <= 0.03928
      ? channel / 12.92
      : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
}

double _luminance(Color color) {
  return 0.2126 * _linearize(color.r) +
      0.7152 * _linearize(color.g) +
      0.0722 * _linearize(color.b);
}

/// Flattens a translucent colour onto an opaque background.
Color _over(Color foreground, Color background) {
  final alpha = foreground.a;
  return Color.from(
    alpha: 1,
    red: foreground.r * alpha + background.r * (1 - alpha),
    green: foreground.g * alpha + background.g * (1 - alpha),
    blue: foreground.b * alpha + background.b * (1 - alpha),
  );
}

double contrastRatio(Color foreground, Color background) {
  final foregroundLuminance = _luminance(foreground);
  final backgroundLuminance = _luminance(background);
  final lighter = math.max(foregroundLuminance, backgroundLuminance);
  final darker = math.min(foregroundLuminance, backgroundLuminance);
  return (lighter + 0.05) / (darker + 0.05);
}

void _expectReadable(String label, Color foreground, Color background) {
  final ratio = contrastRatio(foreground, background);
  expect(
    ratio,
    greaterThanOrEqualTo(4.5),
    reason: '$label is ${ratio.toStringAsFixed(2)}:1',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const ChatPalette light = ChatPalette.light();
  const ChatPalette dark = ChatPalette.dark();

  group('WCAG AA text contrast', () {
    test('light theme', () {
      final scaffold = lightModeTheme.scaffoldBackgroundColor;
      final appBarBackground =
          lightModeTheme.appBarTheme.backgroundColor ?? scaffold;

      _expectReadable(
        'onInputSurface/inputSurface',
        light.onInputSurface,
        light.inputSurface,
      );
      _expectReadable(
        'onInputSurfaceMuted/inputSurface',
        light.onInputSurfaceMuted,
        light.inputSurface,
      );
      _expectReadable(
        'onUserBubble/userBubble',
        light.onUserBubble,
        light.userBubble,
      );
      _expectReadable(
        'onAssistantBubble/assistantBubble',
        light.onAssistantBubble,
        light.assistantBubble,
      );
      _expectReadable(
        'truncated label (onAssistantBubbleMuted/assistantBubble)',
        _over(light.onAssistantBubbleMuted, light.assistantBubble),
        light.assistantBubble,
      );
      _expectReadable(
        'image placeholder (onAssistantBubbleMuted/assistantBubble)',
        _over(light.onAssistantBubbleMuted, light.assistantBubble),
        light.assistantBubble,
      );
      _expectReadable(
        'reasoning label (onReasoningSurfaceMuted/reasoningSurface)',
        _over(light.onReasoningSurfaceMuted, light.reasoningSurface),
        light.reasoningSurface,
      );
      _expectReadable(
        'onErrorSurface/errorSurface',
        light.onErrorSurface,
        _over(light.errorSurface, scaffold),
      );
      _expectReadable('online/appBar', light.online, appBarBackground);
      _expectReadable('offline/appBar', light.offline, appBarBackground);

      final hint = lightModeTheme.inputDecorationTheme;
      _expectReadable(
        'input hint/fill',
        hint.hintStyle!.color!,
        hint.fillColor!,
      );
    });

    test('dark theme', () {
      final scaffold = darkModeTheme.scaffoldBackgroundColor;
      final appBarBackground =
          darkModeTheme.appBarTheme.backgroundColor ?? scaffold;

      _expectReadable(
        'onInputSurface/inputSurface',
        dark.onInputSurface,
        dark.inputSurface,
      );
      _expectReadable(
        'onInputSurfaceMuted/inputSurface',
        dark.onInputSurfaceMuted,
        dark.inputSurface,
      );
      _expectReadable(
        'onUserBubble/userBubble',
        dark.onUserBubble,
        dark.userBubble,
      );
      _expectReadable(
        'onAssistantBubble/assistantBubble',
        dark.onAssistantBubble,
        dark.assistantBubble,
      );
      _expectReadable(
        'truncated label (onAssistantBubbleMuted/assistantBubble)',
        _over(dark.onAssistantBubbleMuted, dark.assistantBubble),
        dark.assistantBubble,
      );
      _expectReadable(
        'image placeholder (onAssistantBubbleMuted/assistantBubble)',
        _over(dark.onAssistantBubbleMuted, dark.assistantBubble),
        dark.assistantBubble,
      );
      _expectReadable(
        'reasoning label (onReasoningSurfaceMuted/reasoningSurface)',
        _over(dark.onReasoningSurfaceMuted, dark.reasoningSurface),
        dark.reasoningSurface,
      );
      _expectReadable(
        'onErrorSurface/errorSurface',
        dark.onErrorSurface,
        _over(dark.errorSurface, scaffold),
      );
      _expectReadable('online/appBar', dark.online, appBarBackground);
      _expectReadable('offline/appBar', dark.offline, appBarBackground);

      final hint = darkModeTheme.inputDecorationTheme;
      _expectReadable(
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
