import 'package:chat_ai_app/core/presentation/clipboard/clipboard_service.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/answer_parts.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/l10n.dart';

class _FakeClipboardService implements ClipboardService {
  _FakeClipboardService({this.result = true});

  final List<String> copied = <String>[];
  final bool result;

  @override
  Future<bool> setText(String text) async {
    copied.add(text);
    return result;
  }
}

class _ThrowingClipboardService implements ClipboardService {
  @override
  Future<bool> setText(String text) async =>
      throw PlatformException(code: 'clipboard-unavailable');
}

Future<void> _pumpButton(
  WidgetTester tester,
  ClipboardService clipboard,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        clipboardServiceProvider.overrideWithValue(clipboard),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CopyAnswerButton(text: 'answer text', foreground: Colors.black),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('CopyAnswerButton copies and confirms a successful write', (
    tester,
  ) async {
    final _FakeClipboardService clipboard = _FakeClipboardService();
    await _pumpButton(tester, clipboard);

    await tester.tap(find.byIcon(Icons.copy_rounded));
    await tester.pump();

    expect(clipboard.copied, <String>['answer text']);
    expect(find.text(enL10n.copiedToClipboard), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a refused write shows no success confirmation', (tester) async {
    final _FakeClipboardService clipboard = _FakeClipboardService(
      result: false,
    );
    await _pumpButton(tester, clipboard);

    await tester.tap(find.byIcon(Icons.copy_rounded));
    await tester.pump();

    expect(clipboard.copied, <String>['answer text']);
    expect(find.text(enL10n.copiedToClipboard), findsNothing);
  });

  testWidgets('a platform exception is contained, not left unhandled', (
    tester,
  ) async {
    await _pumpButton(tester, _ThrowingClipboardService());

    await tester.tap(find.byIcon(Icons.copy_rounded));
    await tester.pump();

    // Reaching this line proves the error did not escape to the zone; the
    // framework fails the test when an async error is unhandled.
    expect(tester.takeException(), isNull);
    expect(find.text(enL10n.copiedToClipboard), findsNothing);
  });
}
