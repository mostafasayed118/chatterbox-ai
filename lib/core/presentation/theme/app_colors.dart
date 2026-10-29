import 'package:flutter/material.dart';

/// Raw palette. Widgets read semantic roles from `ColorScheme` or
/// `ChatPalette`; this file only feeds the theme.
class AppColors {
  static const Color primaryColor = Color(0xFF3369FF);
  static const Color whiteColor = Color(0xFFFFFFFF);
  static const Color blackColor = Color(0xFF000000);
  static const Color whiteLightColor = Color(0xFFF4F4F4);
  static const Color greyColor = Color(0xFF3E3E3E);
  static const Color greyBlueColor = Color(0xFF292D32);

  /// Legacy brand red; the failed-message bubble is a tint of this hue, not
  /// the `error` role ink.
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

  /// Composer drop shadow in the light theme.
  static const Color composerShadowLight = Color(0x14000000);

  /// Composer drop shadow in the dark theme.
  static const Color composerShadowDark = Color(0x40000000);

  /// Bubble surface for assistant messages.
  static const Color assistantBubbleLight = whiteLightColor;

  /// Bubble surface for assistant messages in the dark theme.
  static const Color assistantBubbleDark = greyBlueColor;

  /// Text drawn on [assistantBubbleDark].
  static const Color onAssistantBubbleDark = whiteColor;

  /// Text drawn on [assistantBubbleLight].
  static const Color onAssistantBubbleLight = greyColor;

  /// Intentionally a tint of [redColor], not the `error` role ink.
  static const Color errorBubble = Color(0x33E53935);

  // ColorScheme — light.

  static const Color primaryLight = primaryColor;

  /// Brand ink for text sitting on [surfaceMutedLight]: [primaryLight] is only
  /// 4.15:1 there, this tone clears 4.5:1. Never a fill colour.
  static const Color primaryTextLight = Color(0xFF2A57D8);
  static const Color onPrimaryLight = whiteColor;
  static const Color primaryContainerLight = Color(0xFFE3EAFE);
  static const Color onPrimaryContainerLight = Color(0xFF0B2E7A);
  static const Color secondaryLight = Color(0xFF5F6368);
  static const Color onSecondaryLight = whiteColor;
  static const Color secondaryContainerLight = Color(0xFFE9EDF7);
  static const Color onSecondaryContainerLight = Color(0xFF1A1F2B);
  static const Color errorLight = Color(0xFFB3261E);
  static const Color onErrorLight = whiteColor;
  static const Color errorContainerLight = Color(0xFFFDECEA);
  static const Color onErrorContainerLight = Color(0xFF7A1212);
  static const Color surfaceLight = whiteColor;
  static const Color onSurfaceLight = Color(0xFF111318);
  static const Color onSurfaceVariantLight = Color(0xFF5F6368);

  /// The `surfaceContainerHighest` role: muted card and input fill.
  static const Color surfaceMutedLight = Color(0xFFF4F4F4);

  /// >= 3:1 on [surfaceLight] and on [surfaceMutedLight], where filled inputs
  /// draw their enabled border (WCAG 1.4.11 non-text contrast).
  static const Color outlineLight = Color(0xFF858A93);
  static const Color outlineVariantLight = Color(0xFFE3E5EA);

  // ColorScheme — dark.

  /// Deliberately lighter than [primaryColor]: links and CTAs sit on black.
  static const Color primaryDark = Color(0xFF8FA9FF);
  static const Color onPrimaryDark = Color(0xFF0A1B4D);
  static const Color primaryContainerDark = Color(0xFF1E2A4D);
  static const Color onPrimaryContainerDark = Color(0xFFD6E0FF);
  static const Color secondaryDark = Color(0xFFB0B0B0);
  static const Color onSecondaryDark = Color(0xFF1A1D21);
  static const Color secondaryContainerDark = Color(0xFF262B33);
  static const Color onSecondaryContainerDark = Color(0xFFE3E5EA);
  static const Color errorDark = Color(0xFFF2B8B5);
  static const Color onErrorDark = Color(0xFF601410);
  static const Color errorContainerDark = Color(0xFF3A1D1D);
  static const Color onErrorContainerDark = Color(0xFFF9DEDC);
  static const Color surfaceDark = blackColor;
  static const Color onSurfaceDark = whiteColor;
  static const Color onSurfaceVariantDark = Color(0xFFB0B0B0);

  /// The `surfaceContainerHighest` role: muted card and input fill.
  static const Color surfaceMutedDark = Color(0xFF1A1D21);

  /// >= 3:1 on [surfaceDark] (WCAG 1.4.11 non-text contrast).
  static const Color outlineDark = Color(0xFF7A808A);
  static const Color outlineVariantDark = Color(0xFF2A2E34);
}

/// Corner radii from the design token table.
abstract final class AppRadius {
  static const double sm = 12;
  static const double md = 14;
  static const double card = 16;
  static const double bubble = 20;
  static const double pill = 30;
}
