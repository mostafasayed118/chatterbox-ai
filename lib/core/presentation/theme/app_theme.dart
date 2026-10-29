import 'package:chat_ai_app/core/presentation/theme/app_colors.dart';
import 'package:flutter/material.dart';

class FontSize {
  static const double micro = 11;
  static const double tiny = 12;
  static const double extraSmall = 13;
  static const double small = 14;
  static const double regular = 15;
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
      composerShadow = AppColors.composerShadowLight;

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
      composerShadow = AppColors.composerShadowDark;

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

const ColorScheme _lightScheme = ColorScheme.light(
  primary: AppColors.primaryLight,
  onPrimary: AppColors.onPrimaryLight,
  primaryContainer: AppColors.primaryContainerLight,
  onPrimaryContainer: AppColors.onPrimaryContainerLight,
  secondary: AppColors.secondaryLight,
  onSecondary: AppColors.onSecondaryLight,
  secondaryContainer: AppColors.secondaryContainerLight,
  onSecondaryContainer: AppColors.onSecondaryContainerLight,
  error: AppColors.errorLight,
  onError: AppColors.onErrorLight,
  errorContainer: AppColors.errorContainerLight,
  onErrorContainer: AppColors.onErrorContainerLight,
  surface: AppColors.surfaceLight,
  onSurface: AppColors.onSurfaceLight,
  onSurfaceVariant: AppColors.onSurfaceVariantLight,
  surfaceContainerHighest: AppColors.surfaceMutedLight,
  outline: AppColors.outlineLight,
  outlineVariant: AppColors.outlineVariantLight,
);

const ColorScheme _darkScheme = ColorScheme.dark(
  primary: AppColors.primaryDark,
  onPrimary: AppColors.onPrimaryDark,
  primaryContainer: AppColors.primaryContainerDark,
  onPrimaryContainer: AppColors.onPrimaryContainerDark,
  secondary: AppColors.secondaryDark,
  onSecondary: AppColors.onSecondaryDark,
  secondaryContainer: AppColors.secondaryContainerDark,
  onSecondaryContainer: AppColors.onSecondaryContainerDark,
  error: AppColors.errorDark,
  onError: AppColors.onErrorDark,
  errorContainer: AppColors.errorContainerDark,
  onErrorContainer: AppColors.onErrorContainerDark,
  surface: AppColors.surfaceDark,
  onSurface: AppColors.onSurfaceDark,
  onSurfaceVariant: AppColors.onSurfaceVariantDark,
  surfaceContainerHighest: AppColors.surfaceMutedDark,
  outline: AppColors.outlineDark,
  outlineVariant: AppColors.outlineVariantDark,
);

/// Eight-role type scale; `bodySmall`/`labelMedium` carry the muted role.
TextTheme _textTheme(ColorScheme scheme) {
  final Color text = scheme.onSurface;
  final Color muted = scheme.onSurfaceVariant;
  return TextTheme(
    headlineSmall: TextStyle(
      color: text,
      fontSize: 24,
      fontWeight: FontWeight.w700,
      height: 1.25,
      letterSpacing: 0,
    ),
    titleLarge: TextStyle(
      color: text,
      fontSize: 20,
      fontWeight: FontWeight.w700,
      height: 1.3,
      letterSpacing: 0,
    ),
    titleMedium: TextStyle(
      color: text,
      fontSize: 16,
      fontWeight: FontWeight.w600,
      height: 1.35,
      letterSpacing: 0,
    ),
    bodyLarge: TextStyle(
      color: text,
      fontSize: 16,
      fontWeight: FontWeight.w400,
      height: 1.55,
      letterSpacing: 0,
    ),
    bodyMedium: TextStyle(
      color: text,
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 1.6,
      letterSpacing: 0,
    ),
    bodySmall: TextStyle(
      color: muted,
      fontSize: 13,
      fontWeight: FontWeight.w400,
      height: 1.55,
      letterSpacing: 0,
    ),
    labelLarge: TextStyle(
      color: text,
      fontSize: 16,
      fontWeight: FontWeight.w600,
      height: 1.2,
      letterSpacing: 0,
    ),
    labelMedium: TextStyle(
      color: muted,
      fontSize: 12,
      fontWeight: FontWeight.w500,
      height: 1.3,
      letterSpacing: 0,
    ),
  );
}

/// Every component theme is derived from [scheme], so a role cannot drift.
ThemeData _buildTheme({
  required ColorScheme scheme,
  required ChatPalette palette,
}) {
  final ThemeData base = ThemeData(
    brightness: scheme.brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    textTheme: _textTheme(scheme),
  );
  // Read the merged theme: ThemeData fills in the platform family and
  // decoration, and component styles must match what Text widgets render.
  final TextTheme textTheme = base.textTheme;
  final bool isDark = scheme.brightness == Brightness.dark;
  // Brand ink for text (link/CTA labels). `primary` is only 4.15:1 on the light
  // muted surface, so the light theme uses a darker text tone.
  final Color textPrimary =
      isDark ? scheme.primary : AppColors.primaryTextLight;
  const radiusSm = BorderRadius.all(Radius.circular(AppRadius.sm));
  const radiusMd = BorderRadius.all(Radius.circular(AppRadius.md));
  const radiusCard = BorderRadius.all(Radius.circular(AppRadius.card));
  const radiusPill = BorderRadius.all(Radius.circular(AppRadius.pill));

  return base.copyWith(
    // DropdownMenu/dialog legacy surface: Material defaults this to grey.
    canvasColor: scheme.surfaceContainerHighest,
    appBarTheme: AppBarThemeData(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: textTheme.titleLarge,
      shape: Border(bottom: BorderSide(color: scheme.outlineVariant)),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerHighest,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: radiusCard,
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: textTheme.titleMedium,
      subtitleTextStyle: textTheme.bodySmall,
      iconColor: scheme.onSurfaceVariant,
    ),
    dialogTheme: DialogThemeData(
      // On the black dark surface a dialog needs a lifted fill to read as a
      // surface at all; the hairline keeps both themes' edges visible.
      backgroundColor: isDark ? scheme.surfaceContainerHighest : scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: radiusCard,
        side: BorderSide(color: scheme.outlineVariant),
      ),
      titleTextStyle: textTheme.titleLarge,
      contentTextStyle: textTheme.bodyMedium,
    ),
    // The M3 baseline tints a popup menu with the secondary hue, which reads as
    // a different surface from every other menu-like panel. Pin the token.
    popupMenuTheme: PopupMenuThemeData(color: scheme.surfaceContainerHighest),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 1),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: scheme.surfaceContainerHighest,
      border: OutlineInputBorder(
        borderRadius: radiusMd,
        borderSide: BorderSide(color: scheme.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radiusMd,
        borderSide: BorderSide(color: scheme.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radiusMd,
        borderSide: BorderSide(color: scheme.primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: radiusMd,
        borderSide: BorderSide(color: scheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: radiusMd,
        borderSide: BorderSide(color: scheme.error),
      ),
      hintStyle: textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith<Color>(
          (states) =>
              states.contains(WidgetState.selected)
                  ? scheme.secondaryContainer
                  : Colors.transparent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith<Color>((states) {
          if (states.contains(WidgetState.disabled)) {
            return scheme.onSurfaceVariant;
          }
          return states.contains(WidgetState.selected)
              ? scheme.onSecondaryContainer
              : scheme.onSurface;
        }),
        side: WidgetStatePropertyAll<BorderSide>(
          BorderSide(color: scheme.outline),
        ),
        textStyle: WidgetStatePropertyAll<TextStyle>(textTheme.labelLarge!),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ButtonStyle(
        // resolveWith keeps the disabled state visibly inert; a flat All would
        // paint a disabled CTA with the brand fill.
        backgroundColor: WidgetStateProperty.resolveWith<Color>(
          (states) =>
              states.contains(WidgetState.disabled)
                  ? scheme.surfaceContainerHighest
                  : scheme.primary,
        ),
        foregroundColor: WidgetStateProperty.resolveWith<Color>(
          (states) =>
              states.contains(WidgetState.disabled)
                  ? scheme.onSurfaceVariant
                  : scheme.onPrimary,
        ),
        shape: const WidgetStatePropertyAll<OutlinedBorder>(
          RoundedRectangleBorder(borderRadius: radiusPill),
        ),
        textStyle: WidgetStatePropertyAll<TextStyle>(textTheme.labelLarge!),
        minimumSize: const WidgetStatePropertyAll<Size>(Size.fromHeight(52)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith<Color>(
          (states) =>
              states.contains(WidgetState.disabled)
                  // Material's disabled ink: 38% of onSurface, distinct from the
                  // enabled brand tone even at a glance.
                  ? scheme.onSurface.withValues(alpha: 0.38)
                  : textPrimary,
        ),
        textStyle: WidgetStatePropertyAll<TextStyle>(textTheme.labelLarge!),
      ),
    ),
    chipTheme: ChipThemeData(
      labelStyle: textTheme.bodyMedium,
      shape: RoundedRectangleBorder(
        borderRadius: radiusSm,
        side: BorderSide(color: scheme.outline),
      ),
    ),
    extensions: <ThemeExtension<dynamic>>[palette],
  );
}

final ThemeData lightModeTheme = _buildTheme(
  scheme: _lightScheme,
  palette: const ChatPalette.light(),
);

final ThemeData darkModeTheme = _buildTheme(
  scheme: _darkScheme,
  palette: const ChatPalette.dark(),
);
