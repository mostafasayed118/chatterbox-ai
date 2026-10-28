import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('exactly one recovery code dialog exists', () {
    final hits = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final text = entity.readAsStringSync();
      if (text.contains('class _RecoveryCodeDialog') ||
          text.contains('class RecoveryCodeDialog')) {
        hits.add(entity.path.replaceAll('\\', '/'));
      }
    }
    expect(hits, hasLength(1), reason: hits.join('\n'));
  });
}
