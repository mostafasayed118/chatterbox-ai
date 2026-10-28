import 'package:chat_ai_app/core/presentation/theme/app_colors.dart';
import 'package:flutter/material.dart';

class FontSize {
  static const double micro = 11;
  static const double tiny = 12;
  static const double extraSmall = 13;
  static const double small = 14;
  static const double regular = 15;
  static const double medium = 16;
  static const double large = 20;
  static const double extraLarge = 23;
}

/// Semantic chat colours, resolved from the active theme.
///
/// Widgets read `Theme.of(context).extension<ChatPalette>()` instead of
/// branching on `Theme.of(context).brightness` and hand-picking [AppColors].
@immutable
class ChatPalette extends ThemeExtension<ChatPalette> {
  const ChatPalette({
    required this.inputSurface,
    required this.onInputSurface,
    required this.onInputSurfaceMuted,
    required this.userBubble,
    required this.onUserBubble,
    required this.assistantBubble,
    required this.onAssistantBubble,
    required this.onAssistantBubbleMuted,
    required this.errorSurface,
    required this.onErrorSurface,
    required this.reasoningSurface,
    required this.onReasoningSurface,
    required this.onReasoningSurfaceMuted,
    required this.online,
    required this.offline,
    required this.composerShadow,
  });

  /// Palette registered on [lightModeTheme].
  const ChatPalette.light()
    : inputSurface = AppColors.inputSurfaceLight,
      onInputSurface = AppColors.onInputSurfaceLight,
      onInputSurfaceMuted = AppColors.onInputSurfaceMutedLight,
      userBubble = AppColors.primaryColor,
      onUserBubble = AppColors.whiteColor,
      assistantBubble = AppColors.assistantBubbleLight,
      onAssistantBubble = AppColors.onAssistantBubbleLight,
      onAssistantBubbleMuted = AppColors.onInputSurfaceMutedLight,
      errorSurface = AppColors.errorBubble,
      onErrorSurface = AppColors.greyColor,
      reasoningSurface = AppColors.assistantBubbleLight,
      onReasoningSurface = AppColors.onAssistantBubbleLight,
      onReasoningSurfaceMuted = AppColors.onInputSurfaceMutedLight,
      online = AppColors.onlineLight,
      offline = AppColors.offlineLight,
      composerShadow = AppColors.composerShadow;

  /// Palette registered on [darkModeTheme].
  const ChatPalette.dark()
    : inputSurface = AppColors.inputSurfaceDark,
      onInputSurface = AppColors.onInputSurfaceDark,
      onInputSurfaceMuted = AppColors.onInputSurfaceMutedDark,
      userBubble = AppColors.primaryColor,
      onUserBubble = AppColors.whiteColor,
      assistantBubble = AppColors.assistantBubbleDark,
      onAssistantBubble = AppColors.onAssistantBubbleDark,
      onAssistantBubbleMuted = AppColors.onInputSurfaceMutedDark,
      errorSurface = AppColors.errorBubble,
      onErrorSurface = AppColors.whiteColor,
      reasoningSurface = AppColors.assistantBubbleDark,
      onReasoningSurface = AppColors.onAssistantBubbleDark,
      onReasoningSurfaceMuted = AppColors.onInputSurfaceMutedDark,
      online = AppColors.onlineDark,
      offline = AppColors.offlineDark,
      composerShadow = AppColors.composerShadow;

  /// Composer background.
  final Color inputSurface;

  /// Text typed into the composer.
  final Color onInputSurface;

  /// Composer hint text.
  final Color onInputSurfaceMuted;

  /// Outgoing message bubble.
  final Color userBubble;

  /// Text drawn on [userBubble].
  final Color onUserBubble;

  /// Incoming message bubble.
  final Color assistantBubble;

  /// Text drawn on [assistantBubble].
  final Color onAssistantBubble;

  /// Secondary text drawn on [assistantBubble] (solid, >= 4.5:1).
  final Color onAssistantBubbleMuted;

  /// Tint of a failed assistant message.
  final Color errorSurface;

  /// Text drawn on [errorSurface].
  final Color onErrorSurface;

  /// Surface behind a reasoning trace.
  final Color reasoningSurface;

  /// Text drawn on [reasoningSurface].
  final Color onReasoningSurface;

  /// Secondary text drawn on [reasoningSurface] (solid, >= 4.5:1).
  final Color onReasoningSurfaceMuted;

  /// Connected status colour on the app-bar background.
  final Color online;

  /// Disconnected status colour on the app-bar background.
  final Color offline;

  /// Composer drop shadow.
  final Color composerShadow;

  @override
  ChatPalette copyWith({
    Color? inputSurface,
    Color? onInputSurface,
    Color? onInputSurfaceMuted,
    Color? userBubble,
    Color? onUserBubble,
    Color? assistantBubble,
    Color? onAssistantBubble,
    Color? onAssistantBubbleMuted,
    Color? errorSurface,
    Color? onErrorSurface,
    Color? reasoningSurface,
    Color? onReasoningSurface,
    Color? onReasoningSurfaceMuted,
    Color? online,
    Color? offline,
    Color? composerShadow,
  }) {
    return ChatPalette(
      inputSurface: inputSurface ?? this.inputSurface,
      onInputSurface: onInputSurface ?? this.onInputSurface,
      onInputSurfaceMuted: onInputSurfaceMuted ?? this.onInputSurfaceMuted,
      userBubble: userBubble ?? this.userBubble,
      onUserBubble: onUserBubble ?? this.onUserBubble,
      assistantBubble: assistantBubble ?? this.assistantBubble,
      onAssistantBubble: onAssistantBubble ?? this.onAssistantBubble,
      onAssistantBubbleMuted:
          onAssistantBubbleMuted ?? this.onAssistantBubbleMuted,
      errorSurface: errorSurface ?? this.errorSurface,
      onErrorSurface: onErrorSurface ?? this.onErrorSurface,
      reasoningSurface: reasoningSurface ?? this.reasoningSurface,
      onReasoningSurface: onReasoningSurface ?? this.onReasoningSurface,
      onReasoningSurfaceMuted:
          onReasoningSurfaceMuted ?? this.onReasoningSurfaceMuted,
      online: online ?? this.online,
      offline: offline ?? this.offline,
      composerShadow: composerShadow ?? this.composerShadow,
    );
  }

  @override
  ChatPalette lerp(covariant ChatPalette? other, double t) {
    if (other == null) return this;
    return ChatPalette(
      inputSurface: Color.lerp(inputSurface, other.inputSurface, t)!,
      onInputSurface: Color.lerp(onInputSurface, other.onInputSurface, t)!,
      onInputSurfaceMuted:
          Color.lerp(onInputSurfaceMuted, other.onInputSurfaceMuted, t)!,
      userBubble: Color.lerp(userBubble, other.userBubble, t)!,
      onUserBubble: Color.lerp(onUserBubble, other.onUserBubble, t)!,
      assistantBubble: Color.lerp(assistantBubble, other.assistantBubble, t)!,
      onAssistantBubble:
          Color.lerp(onAssistantBubble, other.onAssistantBubble, t)!,
      onAssistantBubbleMuted:
          Color.lerp(onAssistantBubbleMuted, other.onAssistantBubbleMuted, t)!,
      errorSurface: Color.lerp(errorSurface, other.errorSurface, t)!,
      onErrorSurface: Color.lerp(onErrorSurface, other.onErrorSurface, t)!,
      reasoningSurface:
          Color.lerp(reasoningSurface, other.reasoningSurface, t)!,
      onReasoningSurface:
          Color.lerp(onReasoningSurface, other.onReasoningSurface, t)!,
      onReasoningSurfaceMuted:
          Color.lerp(
            onReasoningSurfaceMuted,
            other.onReasoningSurfaceMuted,
            t,
          )!,
      online: Color.lerp(online, other.online, t)!,
      offline: Color.lerp(offline, other.offline, t)!,
      composerShadow: Color.lerp(composerShadow, other.composerShadow, t)!,
    );
  }
}

// Shared theme properties used by both light and dark themes
final _elevatedButtonTheme = ElevatedButtonThemeData(
  style: ButtonStyle(
    // resolveWith, not All: WidgetStatePropertyAll would paint the disabled
    // state with the brand colour too, so a disabled Continue button looked
    // enabled and taps appeared to do nothing.
    backgroundColor: WidgetStateProperty.resolveWith<Color>((states) {
      if (states.contains(WidgetState.disabled)) {
        return AppColors.greyLightColor;
      }
      return AppColors.primaryColor;
    }),
    foregroundColor: const WidgetStatePropertyAll<Color>(AppColors.whiteColor),
    shape: const WidgetStatePropertyAll<OutlinedBorder>(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(30)),
      ),
    ),
    textStyle: const WidgetStatePropertyAll<TextStyle>(
      TextStyle(
        color: AppColors.whiteColor,
        fontWeight: FontWeight.w600,
        fontSize: FontSize.large,
      ),
    ),
  ),
);

InputDecorationTheme _inputDecorationTheme({
  required Color fillColor,
  required Color hintColor,
}) {
  return InputDecorationTheme(
    filled: true,
    fillColor: fillColor,
    border: const OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(30)),
      borderSide: BorderSide.none,
    ),
    focusedBorder: const OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(30)),
      borderSide: BorderSide.none,
    ),
    enabledBorder: const OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(30)),
      borderSide: BorderSide.none,
    ),
    errorBorder: const OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(30)),
      borderSide: BorderSide(color: AppColors.redColor),
    ),
    focusedErrorBorder: const OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(30)),
      borderSide: BorderSide(color: AppColors.redColor),
    ),
    hintStyle: TextStyle(
      color: hintColor,
      fontWeight: FontWeight.w600,
      fontSize: FontSize.extraSmall,
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
  );
}

final ThemeData lightModeTheme = ThemeData(
  scaffoldBackgroundColor: AppColors.whiteColor,
  brightness: Brightness.light,
  appBarTheme: const AppBarTheme(
    iconTheme: IconThemeData(color: AppColors.blackColor),
    backgroundColor: AppColors.whiteColor,
    elevation: 1,
    centerTitle: false,
  ),
  colorScheme: const ColorScheme.light(
    primary: AppColors.primaryColor,
    secondary: AppColors.whiteColor,
    brightness: Brightness.light,
  ),
  textTheme: const TextTheme(
    bodyLarge: TextStyle(
      color: AppColors.blackColor,
      fontWeight: FontWeight.w800,
      fontSize: FontSize.large,
    ),
    bodyMedium: TextStyle(
      color: AppColors.blackColor,
      fontWeight: FontWeight.w600,
      fontSize: FontSize.medium,
    ),
    bodySmall: TextStyle(
      color: AppColors.greyColor,
      fontWeight: FontWeight.w400,
      fontSize: FontSize.small,
    ),
  ),
  elevatedButtonTheme: _elevatedButtonTheme,
  inputDecorationTheme: _inputDecorationTheme(
    fillColor: AppColors.whiteLightColor,
    hintColor: AppColors.onInputSurfaceMutedLight,
  ),
  extensions: const <ThemeExtension<dynamic>>[ChatPalette.light()],
);

final ThemeData darkModeTheme = ThemeData(
  scaffoldBackgroundColor: AppColors.blackColor,
  brightness: Brightness.dark,
  appBarTheme: const AppBarTheme(
    iconTheme: IconThemeData(color: AppColors.whiteColor),
    backgroundColor: AppColors.blackColor,
    elevation: 1,
    centerTitle: false,
  ),
  colorScheme: const ColorScheme.dark(
    primary: AppColors.primaryColor,
    secondary: AppColors.whiteColor,
    brightness: Brightness.dark,
  ),
  textTheme: const TextTheme(
    bodyLarge: TextStyle(
      color: AppColors.whiteColor,
      fontWeight: FontWeight.w800,
      fontSize: FontSize.large,
    ),
    bodyMedium: TextStyle(
      color: AppColors.whiteColor,
      fontWeight: FontWeight.w600,
      fontSize: FontSize.medium,
    ),
    bodySmall: TextStyle(
      color: AppColors.whiteColor,
      fontWeight: FontWeight.w400,
      fontSize: FontSize.small,
    ),
  ),
  elevatedButtonTheme: _elevatedButtonTheme,
  inputDecorationTheme: _inputDecorationTheme(
    fillColor: AppColors.greyColor,
    hintColor: AppColors.onInputSurfaceMutedDark,
  ),
  extensions: const <ThemeExtension<dynamic>>[ChatPalette.dark()],
);
