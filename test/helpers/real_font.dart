import 'dart:io';

import 'package:flutter/services.dart';

/// The weights a themed layout can ask for.
const List<String> _weights = <String>[
  'roboto-regular.ttf',
  'roboto-medium.ttf',
  'roboto-bold.ttf',
];

/// Registers Roboto under the family the Material theme already names.
///
/// The engine that runs widget tests carries no proportional font, so every
/// `Text` falls back to the test font, which draws one square em per glyph:
/// "ChatterBox AI" measures 260dp at 20px there instead of Roboto's 125dp.
/// A `didExceedMaxLines` assertion about a real layout is then decided by
/// metrics no device has. The three weights are committed under
/// `test/assets/fonts` (Apache-2.0, see `roboto_license.txt`), so CI does not
/// depend on the Flutter SDK's artifact cache; the SDK copy remains a fallback.
///
/// Call from `setUpAll`: this reads a file and loads a font asset, which does
/// not belong inside a test's fake-async zone.
Future<void> loadRealRoboto() async {
  final Directory fonts = _fontsDir();
  final FontLoader loader = FontLoader('Roboto');
  for (final String name in _weights) {
    loader.addFont(
      File(
        '${fonts.path}/$name',
      ).readAsBytes().then((Uint8List bytes) => ByteData.sublistView(bytes)),
    );
  }
  await loader.load();
}

/// Where the test fonts live.
///
/// The committed copy is preferred so CI is hermetic. If it is missing (an
/// older checkout), fall back to the SDK's precached fonts.
Directory _fontsDir() {
  final Directory bundled = Directory('test/assets/fonts');
  if (File('${bundled.path}/roboto-bold.ttf').existsSync()) return bundled;

  final List<String> looked = <String>[];
  for (final String root in _sdkRoots()) {
    final Directory dir = Directory('$root/bin/cache/artifacts/material_fonts');
    if (File('${dir.path}/roboto-bold.ttf').existsSync()) return dir;
    looked.add(dir.path);
  }
  throw StateError(
    'Roboto is missing from test/assets/fonts and the Flutter SDK cache, so '
    'text here would be measured with the 1em-per-glyph test font and the fit '
    'assertions would be meaningless. Restore test/assets/fonts or run '
    '`flutter precache --universal --force`. Looked in: '
    '${looked.join(', ')}',
  );
}

Iterable<String> _sdkRoots() sync* {
  final String? fromEnv = Platform.environment['FLUTTER_ROOT'];
  if (fromEnv != null && fromEnv.isNotEmpty) yield fromEnv;
  Directory dir = File(Platform.resolvedExecutable).parent;
  for (int i = 0; i < 8; i++) {
    final Directory parent = dir.parent;
    if (parent.path == dir.path) return;
    dir = parent;
    yield dir.path;
  }
}
