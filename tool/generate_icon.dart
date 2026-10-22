/// Renders the ChatterBox AI launcher mark with pure raster maths.
///
/// Two 1024x1024 PNGs are produced from vectors, never by upscaling:
///
///   assets/images/icon_app_1024.png        full-bleed #3369FF, white mark
///   assets/images/icon_foreground_1024.png transparent, white mark only
///
/// Geometry lives in a 1024-unit space centred on (512, 512):
///   * bubble body   rounded rect x 236..788, y 272..642, corner radius 112
///   * bubble tail   triangle (330,600) (330,748) (470,630), unioned with body
///   * typing dots   three r=40 circles at y=457, x = 394 / 512 / 630
///
/// Every shape is rasterised at 4x (4096x4096) with hard inside tests and
/// box-averaged down to 1024, which is what gives the edges their anti-aliasing.
///
/// Run from the project root:  dart run tool/generate_icon.dart
/// Output is deterministic and idempotent.
library;

import 'dart:io';

import 'package:image/image.dart' as img;

const int iconSize = 1024;
const int supersample = 4;
const int rasterSize = iconSize * supersample;

final img.ColorRgba8 brandBlue = img.ColorRgba8(51, 105, 255, 255);
final img.ColorRgba8 white = img.ColorRgba8(255, 255, 255, 255);

/// Transparent white: alpha 0 keeps RGB at 255 so box-averaging produces
/// clean edges instead of dark fringes around the bubble.
final img.ColorRgba8 transparentWhite = img.ColorRgba8(255, 255, 255, 0);

const double bubbleLeft = 236;
const double bubbleTop = 272;
const double bubbleRight = 788;
const double bubbleBottom = 642;
const double bubbleRadius = 112;

const double tailAx = 330;
const double tailAy = 600;
const double tailBx = 330;
const double tailBy = 748;
const double tailCx = 470;
const double tailCy = 630;

const double dotRadius = 40;
const double dotY = 457;
const List<double> dotXs = [394, 512, 630];

/// Body plus tail spans 552 x 480 units. The farthest point from the centre is
/// the top-left rounded-corner arc (320.5 units at scale 1), so the adaptive
/// foreground is scaled by 0.97 to pull it inside the 66/108 safe circle
/// (radius 313 units at 1024). No launcher mask can then clip the mark.
const double foregroundScale = 0.97;

Future<void> main() async {
  final assets = Directory('assets/images');
  if (!assets.existsSync()) {
    stderr.writeln('assets/images missing; run from the project root.');
    exitCode = 1;
    return;
  }

  final outputs = <String, img.Image>{
    'assets/images/icon_app_1024.png': _renderSquare(),
    'assets/images/icon_foreground_1024.png': _renderForeground(),
  };

  for (final entry in outputs.entries) {
    final bytes = img.encodePng(entry.value);
    final file = File(entry.key);
    await file.writeAsBytes(bytes, flush: true);
    stdout.writeln(
      'wrote ${entry.key}  '
      '${entry.value.width}x${entry.value.height}  '
      '${bytes.length} bytes',
    );
  }
}

img.Image _renderSquare() {
  final canvas = _blankCanvas(brandBlue);
  _paintMark(canvas, scale: 1);
  return _downsample(canvas);
}

img.Image _renderForeground() {
  final canvas = _blankCanvas(transparentWhite);
  _paintMark(canvas, scale: foregroundScale);
  return _downsample(canvas);
}

img.Image _blankCanvas(img.Color color) {
  final canvas = img.Image(
    width: rasterSize,
    height: rasterSize,
    numChannels: 4,
  );
  return img.fill(canvas, color: color);
}

img.Image _downsample(img.Image canvas) => img.copyResize(
      canvas,
      width: iconSize,
      height: iconSize,
      interpolation: img.Interpolation.average,
    );

void _paintMark(img.Image canvas, {required double scale}) {
  final unitsPerBase = supersample * scale;
  final centre = rasterSize / 2;

  double toRaster(double base) => centre + (base - 512) * unitsPerBase;

  final markLeft = toRaster(bubbleLeft) - 2;
  final markRight = toRaster(bubbleRight) + 2;
  final markTop = toRaster(bubbleTop) - 2;
  final markBottom = toRaster(tailBy) + 2;

  for (var y = markTop.floor(); y <= markBottom.ceil(); y++) {
    final py = y + 0.5;
    final baseY = (py - centre) / unitsPerBase + 512;
    for (var x = markLeft.floor(); x <= markRight.ceil(); x++) {
      final px = x + 0.5;
      final baseX = (px - centre) / unitsPerBase + 512;
      if (_insideRoundedRect(
            baseX,
            baseY,
            bubbleLeft,
            bubbleTop,
            bubbleRight,
            bubbleBottom,
            bubbleRadius,
          ) ||
          _insideTriangle(
            baseX,
            baseY,
            tailAx,
            tailAy,
            tailBx,
            tailBy,
            tailCx,
            tailCy,
          )) {
        canvas.setPixelRgba(x, y, 255, 255, 255, 255);
      }
    }
  }

  for (final dotX in dotXs) {
    final left = (toRaster(dotX - dotRadius) - 2).floor();
    final right = (toRaster(dotX + dotRadius) + 2).ceil();
    final top = (toRaster(dotY - dotRadius) - 2).floor();
    final bottom = (toRaster(dotY + dotRadius) + 2).ceil();
    for (var y = top; y <= bottom; y++) {
      final baseY = (y + 0.5 - centre) / unitsPerBase + 512;
      for (var x = left; x <= right; x++) {
        final baseX = (x + 0.5 - centre) / unitsPerBase + 512;
        final dx = baseX - dotX;
        final dy = baseY - dotY;
        if (dx * dx + dy * dy <= dotRadius * dotRadius) {
          canvas.setPixelRgba(x, y, 51, 105, 255, 255);
        }
      }
    }
  }
}

bool _insideRoundedRect(
  double px,
  double py,
  double left,
  double top,
  double right,
  double bottom,
  double radius,
) {
  if (px < left || px > right || py < top || py > bottom) return false;
  final coreX = px.clamp(left + radius, right - radius);
  final coreY = py.clamp(top + radius, bottom - radius);
  final dx = px - coreX;
  final dy = py - coreY;
  return dx * dx + dy * dy <= radius * radius;
}

bool _insideTriangle(
  double px,
  double py,
  double ax,
  double ay,
  double bx,
  double by,
  double cx,
  double cy,
) {
  final d1 = (bx - ax) * (py - ay) - (by - ay) * (px - ax);
  final d2 = (cx - bx) * (py - by) - (cy - by) * (px - bx);
  final d3 = (ax - cx) * (py - cy) - (ay - cy) * (px - cx);
  final hasNegative = d1 < 0 || d2 < 0 || d3 < 0;
  final hasPositive = d1 > 0 || d2 > 0 || d3 > 0;
  return !(hasNegative && hasPositive);
}
