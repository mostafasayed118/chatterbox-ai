import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/domain/entities/attachment.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/message_bubble.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Message _message({
  AttachmentProvenance provenance = AttachmentProvenance.visionModel,
}) => Message(
  text: 'What is this?',
  role: MessageRole.user,
  attachments: <Attachment>[
    Attachment(
      id: 'a1',
      kind: InputKind.image,
      mime: 'image/png',
      name: 'photo.png',
      sizeBytes: 10,
      sha256: 'h',
      provenance: provenance,
    ),
  ],
);

Future<void> _pump(
  WidgetTester tester,
  Message message, {
  double textScale = 1,
  Size size = const Size(360, 640),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: lightModeTheme,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder:
          (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
      home: Scaffold(body: MessageBubble(message: message)),
    ),
  );
}

void main() {
  testWidgets('a user bubble lists the file and its provenance', (
    WidgetTester tester,
  ) async {
    await _pump(tester, _message());

    expect(find.text('photo.png'), findsOneWidget);
    expect(find.textContaining('Described'), findsOneWidget);
    expect(find.byIcon(Icons.image_outlined), findsOneWidget);
  });

  testWidgets('a native attachment has no provenance label', (
    WidgetTester tester,
  ) async {
    await _pump(tester, _message(provenance: AttachmentProvenance.native));

    expect(find.text('photo.png'), findsOneWidget);
    expect(find.textContaining('Described'), findsNothing);
  });

  testWidgets('the attachments fit at 320dp and text scale 2.0', (
    WidgetTester tester,
  ) async {
    await _pump(tester, _message(), textScale: 2, size: const Size(320, 640));

    expect(tester.takeException(), isNull);
  });
}
