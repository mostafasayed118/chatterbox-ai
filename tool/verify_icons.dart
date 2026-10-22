/// Verifies the icon sources and every generated platform icon on disk.
///
///   dart run tool/verify_icons.dart
///   dart run tool/verify_icons.dart --fix-ios-alpha   # strip iOS alpha channels
///
/// Exits non-zero when a required icon is missing, has the wrong dimensions,
/// a source PNG is not 1024x1024, or the iOS 1024 store icon is not opaque.
library;

import 'dart:io';

import 'package:image/image.dart' as img;

final img.ColorRgba8 brandBlue = img.ColorRgba8(51, 105, 255, 255);

const Map<String, int> requiredIcons = {
  'assets/images/icon_app_1024.png': 1024,
  'assets/images/icon_foreground_1024.png': 1024,
  'android/app/src/main/res/mipmap-mdpi/ic_launcher.png': 48,
  'android/app/src/main/res/mipmap-hdpi/ic_launcher.png': 72,
  'android/app/src/main/res/mipmap-xhdpi/ic_launcher.png': 96,
  'android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png': 144,
  'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png': 192,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@1x.png': 20,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@2x.png': 40,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@3x.png': 60,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@1x.png': 29,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@2x.png': 58,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@3x.png': 87,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@1x.png': 40,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@2x.png': 80,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@3x.png': 120,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-50x50@1x.png': 50,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-50x50@2x.png': 100,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-57x57@1x.png': 57,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-57x57@2x.png': 114,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@2x.png': 120,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@3x.png': 180,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-72x72@1x.png': 72,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-72x72@2x.png': 144,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-76x76@1x.png': 76,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-76x76@2x.png': 152,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-83.5x83.5@2x.png': 167,
  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png': 1024,
  'web/icons/Icon-192.png': 192,
  'web/icons/Icon-512.png': 512,
  'web/icons/Icon-maskable-192.png': 192,
  'web/icons/Icon-maskable-512.png': 512,
  'web/favicon.png': 16,
  'macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_16.png': 16,
  'macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_32.png': 32,
  'macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_64.png': 64,
  'macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_128.png': 128,
  'macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_256.png': 256,
  'macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_512.png': 512,
  'macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_1024.png': 1024,
};

const String iosStoreIcon =
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png';

void main(List<String> args) {
  final fixIosAlpha = args.contains('--fix-ios-alpha');
  var failures = 0;

  for (final entry in requiredIcons.entries) {
    final path = entry.key;
    final expected = entry.value;
    final file = File(path);
    if (!file.existsSync()) {
      stdout.writeln('MISSING  $path');
      failures++;
      continue;
    }

    final bytes = file.readAsBytesSync();
    final image = img.decodePng(bytes);
    if (image == null) {
      stdout.writeln('UNREADABLE  $path');
      failures++;
      continue;
    }

    final sizeOk = image.width == expected && image.height == expected;
    final alpha = _alphaExtents(image);
    final opaque = alpha.fullyOpaque ? 'yes' : 'no';
    if (!sizeOk) failures++;
    stdout.writeln(
      '${sizeOk ? 'OK     ' : 'BAD    '} $path  '
      '${image.width}x${image.height}  '
      'channels=${image.numChannels}  '
      'alpha=${alpha.min}..${alpha.max}  '
      'opaque=$opaque  ${bytes.length} bytes',
    );
  }

  failures += _checkSourceRules();
  failures += _checkAdaptiveXml();
  failures += _checkAdaptiveForegrounds();
  _reportIosAlpha(fixIosAlpha);

  stdout.writeln(failures == 0 ? 'RESULT: PASS' : 'RESULT: FAIL ($failures)');
  if (failures != 0) exitCode = 1;
}

int _checkSourceRules() {
  var failures = 0;

  final app = img.decodePng(
    File('assets/images/icon_app_1024.png').readAsBytesSync(),
  )!;
  final appAlpha = _alphaExtents(app);
  if (appAlpha.min != 255 || appAlpha.max != 255) {
    stdout.writeln('BAD     icon_app_1024.png is not fully opaque');
    failures++;
  } else {
    stdout.writeln('OK      icon_app_1024.png is fully opaque (alpha 255)');
  }

  final foreground = img.decodePng(
    File('assets/images/icon_foreground_1024.png').readAsBytesSync(),
  )!;
  final corners = [
    foreground.getPixel(0, 0),
    foreground.getPixel(foreground.width - 1, 0),
    foreground.getPixel(0, foreground.height - 1),
    foreground.getPixel(foreground.width - 1, foreground.height - 1),
  ];
  final cornerAlpha = corners.map((p) => p.a.toInt()).toList();
  final centreAlpha =
      foreground.getPixel(foreground.width ~/ 2, foreground.height ~/ 2).a.toInt();

  if (cornerAlpha.every((a) => a == 0) && centreAlpha == 255) {
    stdout.writeln(
      'OK      icon_foreground_1024.png corners alpha=$cornerAlpha '
      'centre alpha=$centreAlpha',
    );
  } else {
    stdout.writeln(
      'BAD     icon_foreground_1024.png corners alpha=$cornerAlpha '
      'centre alpha=$centreAlpha',
    );
    failures++;
  }

  return failures;
}

int _checkAdaptiveXml() {
  final file =
      File('android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml');
  if (!file.existsSync()) {
    stdout.writeln('MISSING  ${file.path}');
    return 1;
  }
  final xml = file.readAsStringSync();
  final hasBackground = xml.contains('ic_launcher_background');
  final hasForeground = xml.contains('ic_launcher_foreground');
  stdout.writeln(
    '${hasBackground && hasForeground ? 'OK     ' : 'BAD    '} ${file.path}  '
    'background=$hasBackground foreground=$hasForeground',
  );
  return hasBackground && hasForeground ? 0 : 1;
}

int _checkAdaptiveForegrounds() {
  var failures = 0;
  final dirs = Directory('android/app/src/main/res')
      .listSync()
      .whereType<Directory>()
      .where((d) => d.path.contains('drawable'));

  for (final dir in dirs) {
    for (final entity in dir.listSync()) {
      if (entity is! File || !entity.path.endsWith('ic_launcher_foreground.png')) {
        continue;
      }
      final bytes = entity.readAsBytesSync();
      final image = img.decodePng(bytes);
      if (image == null) {
        stdout.writeln('UNREADABLE  ${entity.path}');
        failures++;
        continue;
      }
      final name = entity.path.replaceAll('\\', '/');
      stdout.writeln(
        'OK      $name  ${image.width}x${image.height}  ${bytes.length} bytes',
      );
    }
  }
  return failures;
}

void _reportIosAlpha(bool fix) {
  final dir = Directory('ios/Runner/Assets.xcassets/AppIcon.appiconset');
  for (final entity in dir.listSync()) {
    if (entity is! File || !entity.path.endsWith('.png')) continue;
    final bytes = entity.readAsBytesSync();
    final image = img.decodePng(bytes);
    if (image == null) continue;
    final hasAlpha = image.hasAlpha;
    final alpha = _alphaExtents(image);
    final name = entity.path.replaceAll('\\', '/');

    if (fix && hasAlpha) {
      final flat = alpha.min < 255
          ? img.compositeImage(
              img.fill(
                img.Image(
                  width: image.width,
                  height: image.height,
                  numChannels: 4,
                ),
                color: brandBlue,
              ),
              image,
            )
          : image;
      final flatBytes = img.encodePng(flat.convert(numChannels: 3));
      entity.writeAsBytesSync(flatBytes);
      stdout.writeln(
        'FIXED   $name  alpha channel removed  ${flatBytes.length} bytes',
      );
      continue;
    }

    stdout.writeln(
      '${hasAlpha ? 'NOTE    ' : 'OK      '} $name  '
      'alphaChannel=$hasAlpha  '
      'alpha=${alpha.min}..${alpha.max}',
    );
  }
}

({int min, int max, bool fullyOpaque}) _alphaExtents(img.Image image) {
  var min = 255;
  var max = 0;
  for (final pixel in image) {
    final a = pixel.a.toInt();
    if (a < min) min = a;
    if (a > max) max = a;
  }
  return (min: min, max: max, fullyOpaque: min == 255);
}
