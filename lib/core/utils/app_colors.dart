import 'package:flutter/material.dart';

class AppColors {
  static const Color primaryColor = Color(0xFF3369FF);
  static const Color whiteColor = Color(0xFFFFFFFF);
  static const Color blackColor = Color(0xFF000000);
  static const Color whiteLightColor = Color(0xFFF4F4F4);
  static const Color greyLightColor = Color(0xFF757575);
  static const Color greyColor = Color(0xFF3E3E3E);
  static const Color greyBlueColor = Color(0xFF292D32);
  static const Color greenColor = Color(0xFF3ABF38);
  static const Color redColor = Color(0xFFE53935);

  /// Composer surface in the light theme.
  static const Color inputSurfaceLight = whiteLightColor;

  /// Composer surface in the dark theme.
  static const Color inputSurfaceDark = greyBlueColor;

  /// Text drawn on [inputSurfaceLight].
  static const Color onInputSurfaceLight = greyColor;

  /// Text drawn on [inputSurfaceDark].
  static const Color onInputSurfaceDark = whiteColor;

  /// Secondary text drawn on [inputSurfaceDark].
  static const Color onInputSurfaceDarkMuted = greyLightColor;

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
