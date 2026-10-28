import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG 2.x relative luminance of an sRGB channel.
double _linearize(double channel) {
  return channel <= 0.03928
      ? channel / 12.92
      : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
}

double luminance(Color color) {
  return 0.2126 * _linearize(color.r) +
      0.7152 * _linearize(color.g) +
      0.0722 * _linearize(color.b);
}

/// Flattens a translucent colour onto an opaque background.
Color compositeOver(Color foreground, Color background) {
  final alpha = foreground.a;
  return Color.from(
    alpha: 1,
    red: foreground.r * alpha + background.r * (1 - alpha),
    green: foreground.g * alpha + background.g * (1 - alpha),
    blue: foreground.b * alpha + background.b * (1 - alpha),
  );
}

double contrastRatio(Color foreground, Color background) {
  final foregroundLuminance = luminance(foreground);
  final backgroundLuminance = luminance(background);
  final lighter = math.max(foregroundLuminance, backgroundLuminance);
  final darker = math.min(foregroundLuminance, backgroundLuminance);
  return (lighter + 0.05) / (darker + 0.05);
}

/// Asserts the pair clears [minimum].
///
/// The default 4.5 is WCAG AA for body text; non-text UI (borders, icons) is
/// checked with [minimum] 3.0 (WCAG 1.4.11).
void expectReadable(
  String label,
  Color foreground,
  Color background, {
  double minimum = 4.5,
}) {
  final ratio = contrastRatio(foreground, background);
  expect(
    ratio,
    greaterThanOrEqualTo(minimum),
    reason: '$label is ${ratio.toStringAsFixed(2)}:1',
  );
}
