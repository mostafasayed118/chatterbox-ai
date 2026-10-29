import 'package:chat_ai_app/core/presentation/theme/app_colors.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/contrast.dart';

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
  if (theme.brightness == Brightness.dark) {
    // A dialog on the black dark surface needs a lifted fill.
    expect(dialog.backgroundColor, scheme.surfaceContainerHighest);
    expect(dialog.backgroundColor, isNot(scheme.surface));
  } else {
    expect(dialog.backgroundColor, scheme.surface);
  }
  expect(dialog.surfaceTintColor, Colors.transparent);
  final RoundedRectangleBorder dialogShape =
      dialog.shape! as RoundedRectangleBorder;
  expect(dialogShape.borderRadius, BorderRadius.circular(AppRadius.card));
  expect(dialogShape.side.color, scheme.outlineVariant);
  expect(dialogShape.side.width, 1);
  expect(dialog.titleTextStyle, text.titleLarge);
  expect(dialog.contentTextStyle, text.bodyMedium);

  // Popup menus carry the same muted panel token as every other menu surface,
  // not Material's secondary-hue baseline.
  expect(theme.popupMenuTheme.color, scheme.surfaceContainerHighest);

  // The hairline is a token, not Material's per-brightness default.
  expect(theme.dividerTheme.color, scheme.outlineVariant);
  expect(theme.dividerTheme.thickness, 1);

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
  expect(elevated.textStyle!.resolve(<WidgetState>{}), text.labelLarge);

  final ButtonStyle textButton = theme.textButtonTheme.style!;
  expect(
    textButton.foregroundColor!.resolve(<WidgetState>{}),
    theme.brightness == Brightness.light
        ? AppColors.primaryTextLight
        : scheme.primary,
  );
  expect(
    textButton.foregroundColor!.resolve(<WidgetState>{WidgetState.disabled}),
    scheme.onSurface.withValues(alpha: 0.38),
  );
  expect(textButton.textStyle!.resolve(<WidgetState>{}), text.labelLarge);

  final ChipThemeData chip = theme.chipTheme;
  expect(chip.labelStyle, text.bodyMedium);
  final RoundedRectangleBorder chipShape =
      chip.shape! as RoundedRectangleBorder;
  expect(chipShape.borderRadius, BorderRadius.circular(AppRadius.sm));
  expect(chipShape.side.color, scheme.outline);
  // The outline comes from the shape alone; leaving `side` set would shadow it.
  expect(chip.side, isNull);

  // Dropdown menus and other canvas consumers must not fall back to grey.
  expect(theme.canvasColor, scheme.surfaceContainerHighest);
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

    test('every role pins letterSpacing to 0 so Arabic never inherits it', () {
      for (final ThemeData theme in <ThemeData>[
        lightModeTheme,
        darkModeTheme,
      ]) {
        final TextTheme text = theme.textTheme;
        final List<TextStyle?> roles = <TextStyle?>[
          text.headlineSmall,
          text.titleLarge,
          text.titleMedium,
          text.bodyLarge,
          text.bodyMedium,
          text.bodySmall,
          text.labelLarge,
          text.labelMedium,
        ];
        expect(roles, hasLength(8));
        for (final TextStyle? style in roles) {
          expect(
            style!.letterSpacing,
            0,
            reason: '${theme.brightness.name} role lost its tracking reset',
          );
        }
      }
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
        expectReadable(
          'onSurfaceVariant/surface',
          scheme.onSurfaceVariant,
          scheme.surface,
        );
        expectReadable(
          'onSurfaceVariant/surfaceContainerHighest',
          scheme.onSurfaceVariant,
          scheme.surfaceContainerHighest,
        );
      }
    });

    test('body text is readable on the scaffold in both themes', () {
      for (final ThemeData theme in <ThemeData>[
        lightModeTheme,
        darkModeTheme,
      ]) {
        expectReadable(
          'bodyLarge/scaffold',
          theme.textTheme.bodyLarge!.color!,
          theme.scaffoldBackgroundColor,
        );
        expectReadable(
          'bodySmall/scaffold',
          theme.textTheme.bodySmall!.color!,
          theme.scaffoldBackgroundColor,
        );
      }
    });

    test('light text-button ink clears 4.5:1 on both light surfaces', () {
      final ColorScheme scheme = lightModeTheme.colorScheme;
      expect(AppColors.primaryTextLight, const Color(0xFF2A57D8));
      // The brand fill stays put: only the text tone moves.
      expect(scheme.primary, AppColors.primaryLight);
      expectReadable(
        'primaryTextLight/surfaceContainerHighest',
        AppColors.primaryTextLight,
        scheme.surfaceContainerHighest,
      );
      expectReadable(
        'primaryTextLight/surface',
        AppColors.primaryTextLight,
        scheme.surface,
      );
    });

    test('outline clears 3:1 on both surface roles in both themes', () {
      for (final ThemeData theme in <ThemeData>[
        lightModeTheme,
        darkModeTheme,
      ]) {
        final ColorScheme scheme = theme.colorScheme;
        expectReadable(
          'outline/surface (${theme.brightness.name})',
          scheme.outline,
          scheme.surface,
          minimum: 3,
        );
        // Filled inputs paint this outline directly on the muted fill.
        expectReadable(
          'outline/surfaceContainerHighest (${theme.brightness.name})',
          scheme.outline,
          scheme.surfaceContainerHighest,
          minimum: 3,
        );
      }
    });

    test('outlineVariant stays a hairline, not a contrast token', () {
      expect(
        lightModeTheme.colorScheme.outlineVariant,
        AppColors.outlineVariantLight,
      );
      expect(
        darkModeTheme.colorScheme.outlineVariant,
        AppColors.outlineVariantDark,
      );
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
