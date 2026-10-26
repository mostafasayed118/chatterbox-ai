import 'dart:io';

import 'package:chat_ai_app/core/utils/app_assets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppAssets', () {
    test('exposes the packaged image paths', () {
      expect(AppAssets.basePath, 'assets/images/');
      expect(AppAssets.onboarding, 'assets/images/onboarding.png');
      expect(AppAssets.icon, 'assets/images/icon.png');
    });

    test('every path exists and is bundled in pubspec', () {
      final String pubspec = File('pubspec.yaml').readAsStringSync();

      for (final String path in <String>[
        AppAssets.onboarding,
        AppAssets.icon,
      ]) {
        expect(File(path).existsSync(), isTrue, reason: '$path is missing');
        expect(
          pubspec,
          contains('- $path'),
          reason: '$path is not declared under flutter.assets',
        );
      }
    });
  });
}
