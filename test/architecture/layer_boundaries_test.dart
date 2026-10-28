import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'import_graph.dart';

void main() {
  test('R1 flags core importing a feature', () {
    final graph = <String, Set<String>>{
      'core/utils/debug_log.dart': <String>{
        'features/chat/widgets/composer.dart',
      },
    };
    final violations = findViolations(graph);
    expect(violations.single.rule, 'R1');
  });

  test('R2 flags a cross-feature import', () {
    final graph = <String, Set<String>>{
      'features/chat/presentation/screens/home_screen.dart': <String>{
        'features/settings/presentation/screens/settings_screen.dart',
      },
    };
    final violations = findViolations(graph);
    expect(violations.single.rule, 'R2');
  });

  test('R3 flags a domain file importing Flutter', () {
    final graph = <String, Set<String>>{
      'core/domain/ports/key_store.dart': <String>{
        'package:flutter/material.dart',
      },
    };
    final violations = findViolations(graph);
    expect(violations.single.rule, 'R3');
  });

  test('R3 flags a domain file importing data', () {
    final graph = <String, Set<String>>{
      'features/chat/domain/services/conversation_service.dart': <String>{
        'features/chat/data/writers/conversation_writer.dart',
      },
    };
    final violations = findViolations(graph);
    expect(violations.single.rule, 'R3');
  });

  test('R3 lets domain import the shared pure layers', () {
    final graph = <String, Set<String>>{
      'features/chat/domain/entities/message.dart': <String>{
        'core/utils/debug_log.dart',
        'core/ai/domain/ai_model.dart',
        'core/domain/ports/key_store.dart',
        'features/chat/domain/entities/conversation.dart',
      },
    };
    expect(findViolations(graph), isEmpty);
  });

  test('R4 flags data importing presentation', () {
    final graph = <String, Set<String>>{
      'features/chat/data/writers/conversation_writer.dart': <String>{
        'features/chat/presentation/providers/chat_state.dart',
      },
    };
    final violations = findViolations(graph);
    expect(violations.single.rule, 'R4');
  });

  test('R6 flags a layer-less file importing data', () {
    final graph = <String, Set<String>>{
      'l10n/generated/app_localizations.dart': <String>{
        'features/chat/data/datasources/prefs_conversation_store.dart',
      },
    };
    final violations = findViolations(graph);
    expect(violations.single.rule, 'R6');
  });

  test('R5 flags presentation importing data', () {
    final graph = <String, Set<String>>{
      'features/chat/presentation/providers/chat_provider.dart': <String>{
        'features/chat/data/datasources/prefs_conversation_store.dart',
      },
    };
    final violations = findViolations(graph);
    expect(violations.single.rule, 'R5');
  });

  test('R7 flags data importing flutter_riverpod', () {
    final graph = <String, Set<String>>{
      'core/data/keys/prefs_key_store.dart': <String>{
        'package:flutter_riverpod/flutter_riverpod.dart',
      },
    };
    final violations = findViolations(graph);
    expect(violations.single.rule, 'R7');
  });

  test('R8 flags a presentation export of data', () {
    const importer = 'core/ai/presentation/providers/ai_providers.dart';
    const exported = 'core/ai/data/base_url.dart';
    final graph = <String, Set<String>>{
      importer: <String>{exported},
    };
    final exports = <String, Set<String>>{
      importer: <String>{exported},
    };
    final violations = findViolations(graph, exports: exports);
    expect(violations.single.rule, 'R8');
  });

  test('R9 flags a feature importing the composition root', () {
    final graph = <String, Set<String>>{
      'features/recovery/presentation/widgets/recovery_code_tile.dart':
          <String>{'app/di/app_providers.dart'},
    };
    final violations = findViolations(graph);
    expect(violations.single.rule, 'R9');
  });

  test('core/utils is importable from domain, data and presentation', () {
    final graph = <String, Set<String>>{
      'features/chat/domain/services/conversation_writer.dart': <String>{
        'core/utils/debug_log.dart',
      },
      'features/notifications/data/platform_notifications.dart': <String>{
        'core/utils/debug_log.dart',
      },
      'features/chat/presentation/widgets/home_app_bar.dart': <String>{
        'core/utils/app_assets.dart',
      },
    };
    expect(findViolations(graph), isEmpty);
  });

  test('reports every violation unfiltered', () {
    final graph = <String, Set<String>>{
      'core/utils/debug_log.dart': <String>{
        'features/chat/widgets/composer.dart',
      },
      'features/chat/presentation/providers/chat_provider.dart': <String>{
        'features/chat/data/datasources/prefs_conversation_store.dart',
      },
    };
    expect(findViolations(graph).map((violation) => violation.rule), <String>[
      'R1',
      'R5',
    ]);
    expect(findViolations(const <String, Set<String>>{}), isEmpty);
  });

  test('buildImportGraph resolves the app package and relative imports', () {
    final root = Directory.systemTemp.createTempSync('import_graph_');
    addTearDown(() => root.deleteSync(recursive: true));
    File('${root.path}/features/chat/domain/a.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync('''
import 'dart:convert';
import 'package:chat_ai_app/core/utils/debug_log.dart';
import 'package:flutter/material.dart';
import '../../data/b.dart' show b;
import './c.dart';
''');

    final graph = buildImportGraph(root: root.path);

    expect(graph['features/chat/domain/a.dart'], <String>{
      'core/utils/debug_log.dart',
      'package:flutter/material.dart',
      'features/data/b.dart',
      'features/chat/domain/c.dart',
    });
  });

  test('lib respects the layer rules', () {
    final graph = buildImportGraph();
    // A vacuous pass is not a pass: an empty or mis-rooted walk would make the
    // rule engine agree with nothing.
    expect(graph, isNotEmpty);
    final violations = findViolations(graph, exports: buildExportGraph());
    expect(violations, isEmpty, reason: violations.join('\n'));
  });
}
