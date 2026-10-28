import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ChatPalette', () {
    test('is registered on both app themes', () {
      expect(lightModeTheme.extension<ChatPalette>(), isNotNull);
      expect(darkModeTheme.extension<ChatPalette>(), isNotNull);
    });

    test('the themes resolve to their own palettes', () {
      expect(
        lightModeTheme.extension<ChatPalette>()!.inputSurface,
        const ChatPalette.light().inputSurface,
      );
      expect(
        darkModeTheme.extension<ChatPalette>()!.inputSurface,
        const ChatPalette.dark().inputSurface,
      );
    });

    test('light and dark differ for the mode-dependent colours', () {
      const ChatPalette light = ChatPalette.light();
      const ChatPalette dark = ChatPalette.dark();

      expect(dark.inputSurface, isNot(light.inputSurface));
      expect(dark.onInputSurface, isNot(light.onInputSurface));
      expect(dark.assistantBubble, isNot(light.assistantBubble));
      expect(dark.onAssistantBubble, isNot(light.onAssistantBubble));
      expect(dark.onErrorSurface, isNot(light.onErrorSurface));
      expect(dark.onReasoningSurface, isNot(light.onReasoningSurface));
      // The outgoing bubble keeps the brand colour in both themes.
      expect(dark.userBubble, light.userBubble);
      expect(dark.onUserBubble, light.onUserBubble);
    });

    test('copyWith changes one role and keeps the others', () {
      const ChatPalette base = ChatPalette.light();
      final ChatPalette changed = base.copyWith(inputSurface: Colors.pink);

      expect(changed.inputSurface, Colors.pink);
      expect(changed.onInputSurface, base.onInputSurface);
      expect(changed.userBubble, base.userBubble);
      expect(changed.errorSurface, base.errorSurface);
    });

    test('lerp starts at light and ends at dark', () {
      const ChatPalette light = ChatPalette.light();
      const ChatPalette dark = ChatPalette.dark();

      final ChatPalette start = light.lerp(dark, 0);
      final ChatPalette end = light.lerp(dark, 1);

      expect(start.inputSurface, light.inputSurface);
      expect(start.onUserBubble, light.onUserBubble);
      expect(start.reasoningSurface, light.reasoningSurface);
      expect(end.inputSurface, dark.inputSurface);
      expect(end.onUserBubble, dark.onUserBubble);
      expect(end.reasoningSurface, dark.reasoningSurface);
    });

    test('lerp without another palette keeps the current one', () {
      const ChatPalette light = ChatPalette.light();
      expect(light.lerp(null, 0.5), light);
    });
  });
}
