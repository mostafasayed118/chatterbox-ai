import 'dart:typed_data';

import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/storage/presentation/providers/settings_repository_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/attachment.dart';
import 'package:chat_ai_app/features/chat/domain/entities/draft_attachment.dart';
import 'package:chat_ai_app/features/chat/domain/ports/attachment_blob_store.dart';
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

class _FakeBlobStore implements AttachmentBlobStore {
  String? writtenId;
  Uint8List? written;
  final List<String> deleted = <String>[];

  @override
  Future<String> write(String id, Uint8List bytes) async {
    writtenId = id;
    written = bytes;
    return '/private/$id.bin';
  }

  @override
  Future<Uint8List?> read(String path) async => null;

  @override
  Future<void> delete(String path) async {
    deleted.add(path);
  }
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

  test(
    'an image with a vision model persists its encrypted original',
    () async {
      final store = _FakeBlobStore();
      final container = await buildChatContainer(
        extraOverrides: <Override>[
          settingsRepositoryProvider.overrideWithValue(
            FakeSettingsRepository(),
          ),
          attachmentBlobStoreProvider.overrideWithValue(store),
          aiModelsProvider.overrideWith(
            (ref) async => <AiModel>[
              const AiModel(id: AiModel.defaultId, supportsVision: true),
            ],
          ),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(draftAttachmentsProvider.notifier)
          .add(_draft(id: 'a1', name: 'photo.png', kind: InputKind.image));

      final DraftEntry entry = container.read(draftAttachmentsProvider).single;
      expect(entry.status, DraftStatus.ready);
      expect(entry.result, isA<ImageAttachment>());
      expect(entry.result!.attachment.localPath, '/private/a1.bin');
      expect(store.writtenId, 'a1');
    },
  );

  test('removing a ready image deletes its blob', () async {
    final store = _FakeBlobStore();
    final container = await buildChatContainer(
      extraOverrides: <Override>[
        settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
        attachmentBlobStoreProvider.overrideWithValue(store),
        aiModelsProvider.overrideWith(
          (ref) async => <AiModel>[
            const AiModel(id: AiModel.defaultId, supportsVision: true),
          ],
        ),
      ],
    );
    addTearDown(container.dispose);

    await container
        .read(draftAttachmentsProvider.notifier)
        .add(_draft(id: 'a1', name: 'photo.png', kind: InputKind.image));

    container.read(draftAttachmentsProvider.notifier).remove('a1');
    await Future<void>.delayed(Duration.zero);

    expect(store.deleted, contains('/private/a1.bin'));
    expect(container.read(draftAttachmentsProvider), isEmpty);
  });

  test('the eleventh attachment is refused by the configured count', () async {
    final container = await buildChatContainer(
      extraOverrides: <Override>[
        settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      ],
    );
    addTearDown(container.dispose);
    final notifier = container.read(draftAttachmentsProvider.notifier);

    for (var i = 0; i < 10; i++) {
      await notifier.add(
        _draft(id: 'a$i', name: 'file$i.txt', kind: InputKind.text),
      );
    }
    await notifier.add(
      _draft(id: 'a10', name: 'file10.txt', kind: InputKind.text),
    );

    final entries = container.read(draftAttachmentsProvider);
    expect(entries[10].status, DraftStatus.failed);
    expect(entries[10].error, DraftError.tooMany);
  });

  test(
    'a rejected oversized file shows a failed entry without a blob',
    () async {
      final store = _FakeBlobStore();
      final container = await buildChatContainer(
        extraOverrides: <Override>[
          settingsRepositoryProvider.overrideWithValue(
            FakeSettingsRepository(),
          ),
          attachmentBlobStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);

      container
          .read(draftAttachmentsProvider.notifier)
          .addRejected(
            id: 'a1',
            name: 'huge.bin',
            mime: 'application/octet-stream',
            kind: InputKind.file,
          );

      final entry = container.read(draftAttachmentsProvider).single;
      expect(entry.status, DraftStatus.failed);
      expect(entry.error, DraftError.tooLarge);
      expect(store.writtenId, isNull);
    },
  );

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

  testWidgets('the strip fits 320dp at text scale 2.0', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final DraftEntry entry = DraftEntry(
      draft: _draft(
        id: 'a1',
        name: 'a-very-long-attachment-name-that-must-wrap.png',
        kind: InputKind.image,
      ),
      status: DraftStatus.failed,
      error: DraftError.totalTooLarge,
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder:
            (BuildContext context, Widget? child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
        home: Scaffold(
          body: AttachmentStrip(entries: <DraftEntry>[entry], onRemove: (_) {}),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });
}
