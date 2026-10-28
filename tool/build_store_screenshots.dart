import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

/// Composes the raw emulator captures into Play-safe store screenshots.
///
/// Raw captures are 1280x2856 (20:9). Google Play rejects anything outside
/// 16:9..9:16, so each shot is scaled to fit a 9:16 canvas (1080x1920) on the
/// brand colour. The full UI stays visible: cropping to 9:16 would cut the
/// composer off.
void main() {
  const int canvasWidth = 1080;
  const int canvasHeight = 1920;
  const int margin = 40;
  const List<int> brandTop = <int>[0x33, 0x69, 0xFF];
  const List<int> brandBottom = <int>[0x14, 0x2E, 0x8A];

  final Directory raw = Directory('store/screenshots/raw');
  final Directory out = Directory('store/screenshots/android');
  out.createSync(recursive: true);

  const Map<String, String> shots = <String, String>{
    's4.png': '01-onboarding.png',
    's5.png': '02-chat-light.png',
    's9.png': '03-chat-dark.png',
    's13.png': '04-chat-arabic.png',
    's7.png': '05-settings-light.png',
    's10.png': '06-settings-dark.png',
  };

  for (final MapEntry<String, String> job in shots.entries) {
    final File file = File('${raw.path}/${job.key}');
    if (!file.existsSync()) {
      stderr.writeln('missing ${file.path}');
      exitCode = 1;
      continue;
    }
    final img.Image? shot = img.decodePng(file.readAsBytesSync());
    if (shot == null) {
      stderr.writeln('cannot decode ${file.path}');
      exitCode = 1;
      continue;
    }

    final img.Image canvas = img.Image(
      width: canvasWidth,
      height: canvasHeight,
    );
    for (var y = 0; y < canvasHeight; y++) {
      final double t = y / (canvasHeight - 1);
      img.drawLine(
        canvas,
        x1: 0,
        y1: y,
        x2: canvasWidth,
        y2: y,
        color: img.ColorRgb8(
          (brandTop[0] + (brandBottom[0] - brandTop[0]) * t).round(),
          (brandTop[1] + (brandBottom[1] - brandTop[1]) * t).round(),
          (brandTop[2] + (brandBottom[2] - brandTop[2]) * t).round(),
        ),
      );
    }

    final double scale = math.min(
      (canvasWidth - margin * 2) / shot.width,
      (canvasHeight - margin * 2) / shot.height,
    );
    final int width = (shot.width * scale).round();
    final int height = (shot.height * scale).round();
    final img.Image resized = img.copyResize(
      shot,
      width: width,
      height: height,
      interpolation: img.Interpolation.cubic,
    );
    img.compositeImage(
      canvas,
      resized,
      dstX: (canvasWidth - width) ~/ 2,
      dstY: (canvasHeight - height) ~/ 2,
    );

    File('${out.path}/${job.value}').writeAsBytesSync(img.encodePng(canvas));
    stdout.writeln('${job.value} -> ${width}x$height inside 1080x1920');
  }

  _featureGraphic(out);
}

/// A minimal 1024x500 Play feature graphic: brand gradient + the store icon.
///
/// No tagline: the bundled bitmap fonts cannot render Arabic, and a half-localised
/// graphic is worse than a clean icon-only one. Replace it with a designed asset
/// before a real submission.
void _featureGraphic(Directory out) {
  const int width = 1024;
  const int height = 500;
  final img.Image canvas = img.Image(width: width, height: height);

  final File iconFile = File('assets/images/icon_app_1024.png');
  final img.Image? icon =
      iconFile.existsSync() ? img.decodePng(iconFile.readAsBytesSync()) : null;

  // Fill with the icon's own corner colour, so the icon's square edge is
  // invisible against the background (a gradient would expose it). A
  // transparent corner falls back to the brand blue.
  final img.Pixel? corner = icon?.getPixel(2, 2);
  final bool opaqueCorner = corner != null && corner.a.toInt() > 0;
  img.fill(
    canvas,
    color:
        opaqueCorner
            ? img.ColorRgb8(
              corner.r.toInt(),
              corner.g.toInt(),
              corner.b.toInt(),
            )
            : img.ColorRgb8(0x33, 0x69, 0xFF),
  );

  if (icon != null) {
    final img.Image sized = img.copyResize(
      icon,
      width: 300,
      height: 300,
      interpolation: img.Interpolation.cubic,
    );
    img.compositeImage(
      canvas,
      sized,
      dstX: (width - 300) ~/ 2,
      dstY: (height - 300) ~/ 2,
    );
  }

  File(
    '${out.path}/feature-graphic-1024x500.png',
  ).writeAsBytesSync(img.encodePng(canvas));
  stdout.writeln('feature-graphic-1024x500.png');
}
