import 'package:flutter/material.dart';

class AppColors {
  static const Color primaryColor = Color(0xFF3369FF);
  static const Color whiteColor = Color(0xFFFFFFFF);
  static const Color blackColor = Color(0xFF000000);
  static const Color whiteLightColor = Color(0xFFF4F4F4);
  static const Color greyLightColor = Color(0xFF757575);
  static const Color greyColor = Color(0xFF3E3E3E);
  static const Color greyBlueColor = Color(0xFF292D32);
  static const Color redColor = Color(0xFFE53935);

  /// Composer surface in the light theme.
  static const Color inputSurfaceLight = whiteLightColor;

  /// Composer surface in the dark theme.
  static const Color inputSurfaceDark = greyBlueColor;

  /// Text drawn on [inputSurfaceLight].
  static const Color onInputSurfaceLight = greyColor;

  /// Text drawn on [inputSurfaceDark].
  static const Color onInputSurfaceDark = whiteColor;

  /// Secondary text drawn on [inputSurfaceLight] (>= 4.5:1).
  static const Color onInputSurfaceMutedLight = Color(0xFF5F6368);

  /// Secondary text drawn on [inputSurfaceDark] (>= 4.5:1).
  static const Color onInputSurfaceMutedDark = Color(0xFFB0B0B0);

  /// Online status dot/text on the light app bar (>= 4.5:1 on white).
  static const Color onlineLight = Color(0xFF1B7F2E);

  /// Online status dot/text on the dark app bar (>= 4.5:1 on black).
  static const Color onlineDark = Color(0xFF7ED87E);

  /// Offline status dot/text on the light app bar (>= 4.5:1 on white).
  static const Color offlineLight = Color(0xFF5F6368);

  /// Offline status dot/text on the dark app bar (>= 4.5:1 on black).
  static const Color offlineDark = Color(0xFFB0B0B0);

  /// Composer drop shadow.
  static const Color composerShadow = Color(0x33757575);

  /// Bubble surface for assistant messages.
  static const Color assistantBubbleLight = whiteLightColor;

  /// Bubble surface for assistant messages in the dark theme.
  static const Color assistantBubbleDark = greyBlueColor;

  /// Text drawn on [assistantBubbleDark].
  static const Color onAssistantBubbleDark = whiteColor;

  /// Text drawn on [assistantBubbleLight].
  static const Color onAssistantBubbleLight = greyColor;

  /// Tint used for a failed assistant message.
  static const Color errorBubble = Color(0x33E53935);
}
