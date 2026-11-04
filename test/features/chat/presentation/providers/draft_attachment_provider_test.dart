import 'dart:typed_data';

import 'package:chat_ai_app/core/storage/presentation/providers/settings_repository_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/attachment.dart';
import 'package:chat_ai_app/features/chat/domain/entities/draft_attachment.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/draft_attachment_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/attachment_strip.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_settings_repository.dart';

DraftAttachment _draft({
  required String id,
  required String name,
  required InputKind kind,
  List<int> bytes = const <int>[104, 105],
}) {
  return DraftAttachment(
    id: id,
    name: name,
    mime: kind == InputKind.image ? 'image/png' : 'text/plain',
    kind: kind,
    bytes: Uint8List.fromList(bytes),
  );
}

void main() {
  test('a text draft becomes ready', () async {
    final container = await buildChatContainer(
      extraOverrides: <Override>[
        settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      ],
    );
    addTearDown(container.dispose);

    await container
        .read(draftAttachmentsProvider.notifier)
        .add(_draft(id: 'a1', name: 'notes.txt', kind: InputKind.text));

    final DraftEntry entry = container.read(draftAttachmentsProvider).single;
    expect(entry.status, DraftStatus.ready);
    expect(entry.result, isA<TextAttachment>());
  });

  test('an image with no vision path fails with a typed reason', () async {
    final container = await buildChatContainer(
      extraOverrides: <Override>[
        settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      ],
    );
    addTearDown(container.dispose);

    await container
        .read(draftAttachmentsProvider.notifier)
        .add(_draft(id: 'a1', name: 'photo.png', kind: InputKind.image));

    final DraftEntry entry = container.read(draftAttachmentsProvider).single;
    expect(entry.status, DraftStatus.failed);
    expect(entry.error, DraftError.unsupported);
  });

  test('remove and clear drop the entries', () async {
    final container = await buildChatContainer(
      extraOverrides: <Override>[
        settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      ],
    );
    addTearDown(container.dispose);
    final notifier = container.read(draftAttachmentsProvider.notifier);

    await notifier.add(_draft(id: 'a1', name: 'one.txt', kind: InputKind.text));
    await notifier.add(_draft(id: 'a2', name: 'two.txt', kind: InputKind.text));
    expect(container.read(draftAttachmentsProvider), hasLength(2));

    notifier.remove('a1');
    expect(container.read(draftAttachmentsProvider).single.draft.id, 'a2');

    notifier.clear();
    expect(container.read(draftAttachmentsProvider), isEmpty);
  });

  testWidgets('the strip shows the name, the status and removes', (
    WidgetTester tester,
  ) async {
    String? removed;
    final DraftEntry entry = DraftEntry(
      draft: _draft(id: 'a1', name: 'photo.png', kind: InputKind.image),
      status: DraftStatus.failed,
      error: DraftError.tooLarge,
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: AttachmentStrip(
            entries: <DraftEntry>[entry],
            onRemove: (String id) => removed = id,
          ),
        ),
      ),
    );

    expect(find.text('photo.png'), findsOneWidget);
    expect(
      find.text('The file is larger than the configured limit.'),
      findsOneWidget,
    );

    await tester.tap(find.byIcon(Icons.close));
    expect(removed, 'a1');
  });
}
