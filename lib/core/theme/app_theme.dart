import 'package:chat_ai_app/core/utils/app_colors.dart';
import 'package:flutter/material.dart';

class FontSize {
  static const double extraSmall = 13;
  static const double small = 14;
  static const double medium = 16;
  static const double large = 20;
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
    foregroundColor: WidgetStateProperty.resolveWith<Color>((states) {
      if (states.contains(WidgetState.disabled)) {
        return AppColors.whiteColor;
      }
      return AppColors.whiteColor;
    }),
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

InputDecorationTheme _inputDecorationTheme({required Color fillColor}) {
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
    hintStyle: const TextStyle(
      color: AppColors.greyLightColor,
      fontWeight: FontWeight.w600,
      fontSize: FontSize.extraSmall,
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
  );
}

ThemeData lightModeTheme = ThemeData(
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
  ),
);

ThemeData darkModeTheme = ThemeData(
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
  inputDecorationTheme: _inputDecorationTheme(fillColor: AppColors.greyColor),
);
