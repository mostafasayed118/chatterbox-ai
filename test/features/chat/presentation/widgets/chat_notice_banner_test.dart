import 'package:chat_ai_app/features/chat/domain/entities/chat_notice.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/chat_notice_banner.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(ChatNotice notice, {VoidCallback? onDismiss}) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: ChatNoticeView(notice: notice, onDismiss: onDismiss ?? () {}),
    ),
  );
}

void main() {
  testWidgets('renders the trimmed count', (WidgetTester tester) async {
    await tester.pumpWidget(
      _app(const ChatNotice(ChatNoticeKind.contextTrimmed, droppedCount: 3)),
    );
    expect(find.textContaining('3'), findsOneWidget);
  });

  testWidgets('renders the filter copy', (WidgetTester tester) async {
    await tester.pumpWidget(
      _app(const ChatNotice(ChatNoticeKind.contentFilter)),
    );
    expect(find.textContaining('safety'), findsOneWidget);
  });

  testWidgets('renders the retry copy', (WidgetTester tester) async {
    await tester.pumpWidget(_app(const ChatNotice(ChatNoticeKind.retrying)));
    expect(find.textContaining('Retrying'), findsOneWidget);
  });

  testWidgets('the close button calls onDismiss', (WidgetTester tester) async {
    var dismissed = false;
    await tester.pumpWidget(
      _app(
        const ChatNotice(ChatNoticeKind.retrying),
        onDismiss: () => dismissed = true,
      ),
    );
    await tester.tap(find.byIcon(Icons.close));
    expect(dismissed, isTrue);
  });
}
