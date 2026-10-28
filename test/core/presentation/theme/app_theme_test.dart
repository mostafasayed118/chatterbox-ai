import 'dart:math' as math;

import 'package:chat_ai_app/core/presentation/theme/app_colors.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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

double _contrastRatio(Color foreground, Color background) {
  final double a = _luminance(foreground);
  final double b = _luminance(background);
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

void _expectReadable(Color foreground, Color background, String label) {
  final double ratio = _contrastRatio(foreground, background);
  expect(
    ratio,
    greaterThanOrEqualTo(4.5),
    reason: '$label is ${ratio.toStringAsFixed(2)}:1',
  );
}

BorderRadius _radiusOf(ShapeBorder shape) {
  return (shape as RoundedRectangleBorder).borderRadius as BorderRadius;
}

void _expectTypeScale(ThemeData theme) {
  final TextTheme text = theme.textTheme;
  final Color muted = theme.colorScheme.onSurfaceVariant;

  void role(
    TextStyle? style,
    double fontSize,
    FontWeight fontWeight,
    double height,
  ) {
    expect(style, isNotNull);
    expect(style!.fontSize, fontSize);
    expect(style.fontWeight, fontWeight);
    expect(style.height, height);
  }

  role(text.headlineSmall, 24, FontWeight.w700, 1.25);
  role(text.titleLarge, 20, FontWeight.w700, 1.3);
  role(text.titleMedium, 16, FontWeight.w600, 1.35);
  role(text.bodyLarge, 16, FontWeight.w400, 1.55);
  role(text.bodyMedium, 14, FontWeight.w400, 1.6);
  role(text.bodySmall, 13, FontWeight.w400, 1.55);
  role(text.labelLarge, 16, FontWeight.w600, 1.2);
  role(text.labelMedium, 12, FontWeight.w500, 1.3);

  expect(text.bodyLarge!.fontSize, 16);
  expect(text.bodySmall!.color, isNot(text.bodyLarge!.color));
  expect(text.bodySmall!.color, muted);
  expect(text.labelMedium!.color, muted);
}

void _expectComponents(ThemeData theme) {
  final ColorScheme scheme = theme.colorScheme;
  final TextTheme text = theme.textTheme;

  final AppBarThemeData appBar = theme.appBarTheme;
  expect(appBar.backgroundColor, scheme.surface);
  expect(appBar.foregroundColor, scheme.onSurface);
  expect(appBar.elevation, 0);
  expect(appBar.scrolledUnderElevation, 0);
  expect(appBar.surfaceTintColor, Colors.transparent);
  expect(appBar.titleTextStyle, text.titleLarge);
  final ShapeBorder appBarShape = appBar.shape!;
  expect(appBarShape, isA<Border>());
  final Border border = appBarShape as Border;
  expect(border.bottom.width, 1);
  expect(border.bottom.color, scheme.outlineVariant);

  final CardThemeData card = theme.cardTheme;
  expect(card.elevation, 0);
  expect(card.color, scheme.surfaceContainerHighest);
  expect(card.margin, EdgeInsets.zero);
  expect(_radiusOf(card.shape!), BorderRadius.circular(AppRadius.card));
  expect(
    (card.shape! as RoundedRectangleBorder).side.color,
    scheme.outlineVariant,
  );

  final ListTileThemeData tile = theme.listTileTheme;
  expect(tile.titleTextStyle!.fontSize, 16);
  expect(tile.titleTextStyle, text.titleMedium);
  expect(tile.subtitleTextStyle, text.bodySmall);
  expect(tile.iconColor, scheme.onSurfaceVariant);
  expect(tile.contentPadding, isNull);

  final DialogThemeData dialog = theme.dialogTheme;
  expect(dialog.backgroundColor, scheme.surface);
  expect(_radiusOf(dialog.shape!), BorderRadius.circular(AppRadius.card));
  expect(dialog.titleTextStyle, text.titleLarge);
  expect(dialog.contentTextStyle, text.bodyMedium);

  final InputDecorationThemeData input = theme.inputDecorationTheme;
  expect(input.filled, isTrue);
  expect(input.fillColor, scheme.surfaceContainerHighest);
  expect(input.hintStyle!.color, scheme.onSurfaceVariant);
  expect(
    input.contentPadding,
    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  );
  InputBorder borderFor(InputBorder? value) {
    expect(value, isA<OutlineInputBorder>());
    return value!;
  }

  final OutlineInputBorder enabled =
      borderFor(input.enabledBorder) as OutlineInputBorder;
  expect(enabled.borderRadius, BorderRadius.circular(AppRadius.md));
  expect(enabled.borderSide.color, scheme.outline);
  expect(enabled.borderSide.width, 1);
  final OutlineInputBorder focused =
      borderFor(input.focusedBorder) as OutlineInputBorder;
  expect(focused.borderRadius, BorderRadius.circular(AppRadius.md));
  expect(focused.borderSide.color, scheme.primary);
  expect(focused.borderSide.width, 1.5);
  final OutlineInputBorder errored =
      borderFor(input.errorBorder) as OutlineInputBorder;
  expect(errored.borderSide.color, scheme.error);
  expect(errored.borderSide.width, 1);
  final OutlineInputBorder focusedErrored =
      borderFor(input.focusedErrorBorder) as OutlineInputBorder;
  expect(focusedErrored.borderSide.color, scheme.error);

  final ButtonStyle segmented = theme.segmentedButtonTheme.style!;
  expect(
    segmented.backgroundColor!.resolve(<WidgetState>{WidgetState.selected}),
    scheme.secondaryContainer,
  );
  expect(
    segmented.foregroundColor!.resolve(<WidgetState>{WidgetState.selected}),
    scheme.onSecondaryContainer,
  );
  expect(
    segmented.side!.resolve(<WidgetState>{}),
    BorderSide(color: scheme.outline),
  );
  expect(segmented.textStyle!.resolve(<WidgetState>{}), text.labelLarge);

  final ButtonStyle elevated = theme.elevatedButtonTheme.style!;
  expect(elevated.backgroundColor!.resolve(<WidgetState>{}), scheme.primary);
  expect(elevated.foregroundColor!.resolve(<WidgetState>{}), scheme.onPrimary);
  expect(
    elevated.backgroundColor!.resolve(<WidgetState>{WidgetState.disabled}),
    scheme.surfaceContainerHighest,
  );
  expect(
    elevated.foregroundColor!.resolve(<WidgetState>{WidgetState.disabled}),
    scheme.onSurfaceVariant,
  );
  expect(
    _radiusOf(elevated.shape!.resolve(<WidgetState>{})! as ShapeBorder),
    BorderRadius.circular(AppRadius.pill),
  );
  expect(
    elevated.minimumSize!.resolve(<WidgetState>{}),
    const Size.fromHeight(52),
  );

  final ButtonStyle textButton = theme.textButtonTheme.style!;
  expect(textButton.foregroundColor!.resolve(<WidgetState>{}), scheme.primary);
  expect(textButton.textStyle!.resolve(<WidgetState>{}), text.labelLarge);

  final ChipThemeData chip = theme.chipTheme;
  expect(chip.labelStyle, text.bodyMedium);
  expect(_radiusOf(chip.shape!), BorderRadius.circular(AppRadius.sm));
  expect(chip.side!.color, scheme.outline);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ColorScheme', () {
    test('light theme fills every audited role', () {
      final ColorScheme scheme = lightModeTheme.colorScheme;
      expect(scheme.brightness, Brightness.light);
      expect(scheme.primary, AppColors.primaryLight);
      expect(scheme.onPrimary, AppColors.onPrimaryLight);
      expect(scheme.primaryContainer, AppColors.primaryContainerLight);
      expect(scheme.onPrimaryContainer, AppColors.onPrimaryContainerLight);
      expect(scheme.secondary, AppColors.secondaryLight);
      expect(scheme.onSecondary, AppColors.onSecondaryLight);
      expect(scheme.secondaryContainer, AppColors.secondaryContainerLight);
      expect(scheme.onSecondaryContainer, AppColors.onSecondaryContainerLight);
      expect(scheme.error, AppColors.errorLight);
      expect(scheme.onError, AppColors.onErrorLight);
      expect(scheme.errorContainer, AppColors.errorContainerLight);
      expect(scheme.onErrorContainer, AppColors.onErrorContainerLight);
      expect(scheme.surface, AppColors.surfaceLight);
      expect(scheme.onSurface, AppColors.onSurfaceLight);
      expect(scheme.onSurfaceVariant, AppColors.onSurfaceVariantLight);
      expect(scheme.surfaceContainerHighest, AppColors.surfaceMutedLight);
      expect(scheme.outline, AppColors.outlineLight);
      expect(scheme.outlineVariant, AppColors.outlineVariantLight);
    });

    test('dark theme fills every audited role', () {
      final ColorScheme scheme = darkModeTheme.colorScheme;
      expect(scheme.brightness, Brightness.dark);
      // Deliberately lighter than the brand blue: link/CTA contrast on black.
      expect(scheme.primary, AppColors.primaryDark);
      expect(scheme.onPrimary, AppColors.onPrimaryDark);
      expect(scheme.primaryContainer, AppColors.primaryContainerDark);
      expect(scheme.onPrimaryContainer, AppColors.onPrimaryContainerDark);
      expect(scheme.secondary, AppColors.secondaryDark);
      expect(scheme.onSecondary, AppColors.onSecondaryDark);
      expect(scheme.secondaryContainer, AppColors.secondaryContainerDark);
      expect(scheme.onSecondaryContainer, AppColors.onSecondaryContainerDark);
      expect(scheme.error, AppColors.errorDark);
      expect(scheme.onError, AppColors.onErrorDark);
      expect(scheme.errorContainer, AppColors.errorContainerDark);
      expect(scheme.onErrorContainer, AppColors.onErrorContainerDark);
      expect(scheme.surface, AppColors.surfaceDark);
      expect(scheme.onSurface, AppColors.onSurfaceDark);
      expect(scheme.onSurfaceVariant, AppColors.onSurfaceVariantDark);
      expect(scheme.surfaceContainerHighest, AppColors.surfaceMutedDark);
      expect(scheme.outline, AppColors.outlineDark);
      expect(scheme.outlineVariant, AppColors.outlineVariantDark);
    });

    test('secondaryContainer is never the secondary fill', () {
      for (final ThemeData theme in <ThemeData>[
        lightModeTheme,
        darkModeTheme,
      ]) {
        expect(
          theme.colorScheme.secondaryContainer,
          isNot(theme.colorScheme.secondary),
        );
      }
    });

    test('themes consume the token schemes', () {
      expect(lightModeTheme.scaffoldBackgroundColor, AppColors.surfaceLight);
      expect(darkModeTheme.scaffoldBackgroundColor, AppColors.surfaceDark);
      expect(lightModeTheme.brightness, Brightness.light);
      expect(darkModeTheme.brightness, Brightness.dark);
    });
  });

  group('TextTheme', () {
    test('light theme carries the eight-role scale', () {
      _expectTypeScale(lightModeTheme);
    });

    test('dark theme carries the eight-role scale', () {
      _expectTypeScale(darkModeTheme);
    });
  });

  group('Component themes', () {
    test('light theme derives from the light scheme', () {
      _expectComponents(lightModeTheme);
    });

    test('dark theme derives from the dark scheme', () {
      _expectComponents(darkModeTheme);
    });

    test('the three-style typography is gone', () {
      // The old theme set bodyLarge to 20/w800, which also styled list tiles
      // and Material input text.
      expect(lightModeTheme.textTheme.bodyLarge!.fontSize, isNot(20));
      expect(lightModeTheme.textTheme.bodyLarge!.fontWeight, FontWeight.w400);
      expect(darkModeTheme.textTheme.bodyLarge!.fontWeight, FontWeight.w400);
    });
  });

  group('Accessibility', () {
    test('onSurfaceVariant is readable on both surfaces in both themes', () {
      for (final ThemeData theme in <ThemeData>[
        lightModeTheme,
        darkModeTheme,
      ]) {
        final ColorScheme scheme = theme.colorScheme;
        _expectReadable(
          scheme.onSurfaceVariant,
          scheme.surface,
          'onSurfaceVariant/surface',
        );
        _expectReadable(
          scheme.onSurfaceVariant,
          scheme.surfaceContainerHighest,
          'onSurfaceVariant/surfaceContainerHighest',
        );
      }
    });

    test('body text is readable on the scaffold in both themes', () {
      for (final ThemeData theme in <ThemeData>[
        lightModeTheme,
        darkModeTheme,
      ]) {
        _expectReadable(
          theme.textTheme.bodyLarge!.color!,
          theme.scaffoldBackgroundColor,
          'bodyLarge/scaffold',
        );
        _expectReadable(
          theme.textTheme.bodySmall!.color!,
          theme.scaffoldBackgroundColor,
          'bodySmall/scaffold',
        );
      }
    });
  });

  group('ChatPalette', () {
    test('composer shadow is theme-specific', () {
      expect(
        const ChatPalette.light().composerShadow,
        AppColors.composerShadowLight,
      );
      expect(
        const ChatPalette.dark().composerShadow,
        AppColors.composerShadowDark,
      );
      expect(
        lightModeTheme.extension<ChatPalette>()!.composerShadow,
        AppColors.composerShadowLight,
      );
      expect(
        darkModeTheme.extension<ChatPalette>()!.composerShadow,
        AppColors.composerShadowDark,
      );
    });
  });
}
