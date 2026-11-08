import 'package:chat_ai_app/core/presentation/clipboard/clipboard_service.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/code_block.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/l10n.dart';

class _FakeClipboard implements ClipboardService {
  String? written;

  @override
  Future<bool> setText(String text) async {
    written = text;
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('reads the fenced language and falls back to plain text', () {
    expect(codeLanguage('language-dart'), 'dart');
    expect(codeLanguage('language-python'), 'python');
    expect(codeLanguage(''), 'plaintext');
    expect(codeLanguage('language-not-a-language'), 'plaintext');
  });

  testWidgets('a fenced block renders a copy button that copies the code', (
    WidgetTester tester,
  ) async {
    final clipboard = _FakeClipboard();
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          clipboardServiceProvider.overrideWithValue(clipboard),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: MarkdownBody(
              data: '```dart\nvoid main() {}\n```\n',
              builders: <String, MarkdownElementBuilder>{
                'pre': LtrCodeBlockBuilder(foreground: Colors.black),
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('DART'), findsOneWidget);
    expect(find.byTooltip(enL10n.copyCode), findsOneWidget);

    await tester.tap(find.byTooltip(enL10n.copyCode));
    await tester.pump();

    expect(clipboard.written, 'void main() {}');
    expect(find.text(enL10n.copiedToClipboard), findsOneWidget);
  });
}
