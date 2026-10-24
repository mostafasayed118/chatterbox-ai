import 'package:chat_ai_app/core/services/clipboard_service.dart';
import 'package:chat_ai_app/features/chat/widgets/answer_parts.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/l10n.dart';

class _FakeClipboardService implements ClipboardService {
  final List<String> copied = <String>[];

  @override
  Future<void> setText(String text) async => copied.add(text);
}

void main() {
  testWidgets('CopyAnswerButton copies through the clipboard service', (
    tester,
  ) async {
    final _FakeClipboardService clipboard = _FakeClipboardService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          clipboardServiceProvider.overrideWithValue(clipboard),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: CopyAnswerButton(
              text: 'answer text',
              foreground: Colors.black,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.copy_rounded));
    await tester.pump();

    expect(clipboard.copied, <String>['answer text']);
    expect(find.text(enL10n.copiedToClipboard), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
  });
}
