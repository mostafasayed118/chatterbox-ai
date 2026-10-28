import 'package:chat_ai_app/core/presentation/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppColors', () {
    test('brand primitives keep their exact values', () {
      expect(AppColors.primaryColor, const Color(0xFF3369FF));
      expect(AppColors.whiteColor, const Color(0xFFFFFFFF));
      expect(AppColors.blackColor, const Color(0xFF000000));
      expect(AppColors.redColor, const Color(0xFFE53935));
    });

    test('semantic surfaces alias the documented primitives', () {
      expect(AppColors.inputSurfaceLight, AppColors.whiteLightColor);
      expect(AppColors.inputSurfaceDark, AppColors.greyBlueColor);
      expect(AppColors.onInputSurfaceLight, AppColors.greyColor);
      expect(AppColors.onInputSurfaceDark, AppColors.whiteColor);
      expect(AppColors.assistantBubbleLight, AppColors.whiteLightColor);
      expect(AppColors.assistantBubbleDark, AppColors.greyBlueColor);
      expect(AppColors.onAssistantBubbleLight, AppColors.greyColor);
      expect(AppColors.onAssistantBubbleDark, AppColors.whiteColor);
    });

    test('translucent overlays carry the documented alpha', () {
      expect(AppColors.composerShadowLight.a, closeTo(0x14 / 0xFF, 0.001));
      expect(AppColors.composerShadowDark.a, closeTo(0x40 / 0xFF, 0.001));
      expect(AppColors.errorBubble.a, closeTo(0x33 / 0xFF, 0.001));
    });

    test('light and dark status colours are not identical', () {
      expect(AppColors.onlineLight, isNot(AppColors.onlineDark));
      expect(AppColors.offlineLight, isNot(AppColors.offlineDark));
      expect(
        AppColors.onInputSurfaceMutedLight,
        isNot(AppColors.onInputSurfaceMutedDark),
      );
    });
  });
}
