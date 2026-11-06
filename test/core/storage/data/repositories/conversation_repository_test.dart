import 'dart:io';
import 'dart:typed_data';

import 'package:chat_ai_app/core/storage/data/crypto/field_cipher_impl.dart';
import 'package:chat_ai_app/core/storage/data/database/app_database.dart'
    as sql;
import 'package:chat_ai_app/features/chat/data/repositories/conversation_repository_impl.dart';
import 'package:chat_ai_app/features/chat/domain/ports/attachment_blob_store.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_repository.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/attachment.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/sqlite_test_bootstrap.dart';
import '../../../../helpers/fake_attachment_blob_store.dart';

ConversationRepositoryImpl _repo(
  sql.AppDatabase db, {
  AttachmentBlobStore? blobs,
}) => ConversationRepositoryImpl(
  database: db,
  cipher: FieldCipherImpl(
    Uint8List.fromList(<int>[for (var i = 0; i < 32; i++) i]),
  ),
  blobs: blobs,
  clock: () => 300,
);

Conversation _first() => const Conversation(
  id: 'c1',
  title: 'Alpha',
  messages: <Message>[
    Message(text: 'hello', role: MessageRole.user),
    Message(text: 'hi', role: MessageRole.assistant),
  ],
  updatedAtMs: 100,
);

Conversation _second() => const Conversation(
  id: 'c2',
  title: 'Beta',
  messages: <Message>[Message(text: 'second', role: MessageRole.user)],
  updatedAtMs: 200,
);

void main() {
  setUpAll(configureSqliteForTests);

  test('loadPage returns the newest page and the total', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = _repo(db);
    await repo.save(_first());
    await repo.save(_second());

    final page = await repo.loadPage(limit: 1);
    expect(page.total, 2);
    expect(page.items.single.id, 'c2');
    expect(page.items.single.title, 'Beta');
    expect(page.hasMore, isTrue);
  });

  test('rename updates only the title and timestamp', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = _repo(db);
    await repo.save(_first());

    await repo.rename('c1', 'Renamed');

    final loaded = await repo.load('c1');
    expect(loaded!.title, 'Renamed');
    expect(loaded.updatedAtMs, 300);
    expect(loaded.messages.map((Message m) => m.text), <String>[
      'hello',
      'hi',
    ], reason: 'a rename must never rewrite the message table');
  });

  test('appendMessage keeps sequence order and the count', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = _repo(db);
    await repo.save(_first());

    await repo.appendMessage(
      'c1',
      const Message(text: 'third', role: MessageRole.assistant),
    );
    await repo.appendMessage(
      'c1',
      const Message(text: 'fourth', role: MessageRole.user),
    );

    final page = await repo.loadMessages('c1');
    expect(page.items.map((Message m) => m.text), <String>[
      'hello',
      'hi',
      'third',
      'fourth',
    ]);
    final conversation = await repo.load('c1');
    expect(conversation!.messages, hasLength(4));
  });

  test('deleting a conversation removes its attachment blobs', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = FakeAttachmentBlobStore();
    final repo = _repo(db, blobs: store);
    const attachment = Attachment(
      id: 'att1',
      kind: InputKind.image,
      mime: 'image/png',
      name: 'photo.png',
      sizeBytes: 3,
      sha256: 'abc',
      localPath: '/private/att1.bin',
    );
    await repo.save(
      const Conversation(
        id: 'c1',
        title: 'With image',
        messages: <Message>[
          Message(
            text: 'see image',
            role: MessageRole.user,
            attachments: <Attachment>[attachment],
          ),
        ],
        updatedAtMs: 1,
      ),
    );

    await repo.delete('c1');

    expect(store.deleted, contains('/private/att1.bin'));
  });

  test('a save that drops a message removes its attachment blob', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = FakeAttachmentBlobStore();
    final repo = _repo(db, blobs: store);
    const attachment = Attachment(
      id: 'att1',
      kind: InputKind.image,
      mime: 'image/png',
      name: 'photo.png',
      sizeBytes: 3,
      sha256: 'abc',
      localPath: '/private/att1.bin',
    );
    const withImage = Conversation(
      id: 'c1',
      title: 'Thread',
      messages: <Message>[
        Message(
          text: 'first',
          role: MessageRole.user,
          attachments: <Attachment>[attachment],
        ),
        Message(text: 'answer', role: MessageRole.assistant),
      ],
      updatedAtMs: 1,
    );
    const withoutImage = Conversation(
      id: 'c1',
      title: 'Thread',
      messages: <Message>[Message(text: 'answer', role: MessageRole.assistant)],
      updatedAtMs: 2,
    );

    await repo.save(withImage);
    await repo.save(withoutImage);

    expect(store.deleted, contains('/private/att1.bin'));
  });

  test('clear removes every attachment blob', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = FakeAttachmentBlobStore();
    final repo = _repo(db, blobs: store);
    const attachment = Attachment(
      id: 'att1',
      kind: InputKind.image,
      mime: 'image/png',
      name: 'photo.png',
      sizeBytes: 3,
      sha256: 'abc',
      localPath: '/private/att1.bin',
    );
    await repo.save(
      const Conversation(
        id: 'c1',
        title: 'Thread',
        messages: <Message>[
          Message(
            text: 'first',
            role: MessageRole.user,
            attachments: <Attachment>[attachment],
          ),
        ],
        updatedAtMs: 1,
      ),
    );

    await repo.clear();

    expect(store.deleted, contains('/private/att1.bin'));
  });

  test('an attachment round-trips and its derived text is encrypted', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = _repo(db);
    const attachment = Attachment(
      id: 'att1',
      kind: InputKind.text,
      mime: 'text/plain',
      name: 'notes.txt',
      sizeBytes: 12,
      sha256: 'abc',
      derivedText: 'secret body',
      localPath: '/private/att1.bin',
      provenance: AttachmentProvenance.native,
    );
    await repo.save(
      const Conversation(
        id: 'c1',
        title: 'With file',
        messages: <Message>[
          Message(
            text: 'see file',
            role: MessageRole.user,
            attachments: <Attachment>[attachment],
          ),
        ],
        updatedAtMs: 1,
      ),
    );

    final Conversation? loaded = await repo.load('c1');
    expect(loaded!.messages.single.attachments, <Attachment>[attachment]);

    final sql.Attachment row = await db.select(db.attachments).getSingle();
    expect(row.kind, 'text');
    expect(row.encryptedPath, '/private/att1.bin');
    expect(row.provenance, 'native');
    expect(row.encryptedDerived, isNot(contains('secret body')));
  });

  test('a full save keeps the attachment metadata and path', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = _repo(db);
    const attachment = Attachment(
      id: 'att1',
      kind: InputKind.text,
      mime: 'text/plain',
      name: 'notes.txt',
      sizeBytes: 12,
      sha256: 'abc',
      localPath: '/private/att1.bin',
    );
    const conversation = Conversation(
      id: 'c1',
      title: 'With file',
      messages: <Message>[
        Message(
          text: 'see file',
          role: MessageRole.user,
          attachments: <Attachment>[attachment],
        ),
      ],
      updatedAtMs: 1,
    );

    await repo.save(conversation);
    await repo.save(conversation);

    expect((await repo.load('c1'))!.messages.single.attachments, <Attachment>[
      attachment,
    ]);
  });

  test('loadEarlier walks backwards without repeating the page', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = _repo(db);
    await repo.save(_first());

    final earlier = await repo.loadEarlier('c1', beforeSeq: 2);
    expect(earlier.items.single.text, 'hello');
    expect(earlier.hasMore, isFalse);
  });

  test('saves and loads per-chat instructions', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = _repo(db);

    await repo.save(_first().copyWith(systemPrompt: 'Be brief.'));

    expect((await repo.load('c1'))!.systemPrompt, 'Be brief.');
    expect(
      (await repo.loadPage()).items.single.systemPrompt,
      'Be brief.',
      reason: 'a summary must carry the instructions for the placeholder path',
    );
  });

  test('setSystemPrompt updates only the instructions', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = _repo(db);
    await repo.save(_first());

    await repo.setSystemPrompt('c1', '  Answer in Arabic.  ');

    final loaded = await repo.load('c1');
    expect(loaded!.systemPrompt, 'Answer in Arabic.');
    expect(loaded.updatedAtMs, 300);
    expect(loaded.messages.map((Message m) => m.text), <String>[
      'hello',
      'hi',
    ], reason: 'instructions must never rewrite the message table');

    await repo.setSystemPrompt('c1', '   ');
    expect((await repo.load('c1'))!.systemPrompt, isNull);
  });

  test('delete removes the conversation and cascades its messages', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = _repo(db);
    await repo.save(_first());

    await repo.delete('c1');
    expect(await repo.load('c1'), isNull);
    expect((await repo.loadMessages('c1')).items, isEmpty);
  });

  test('searches past the recent window', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = _repo(db);
    // The oldest thread carries the only match, just outside the old
    // 500-row scan window.
    for (var i = 0; i < 501; i++) {
      await repo.save(
        Conversation(
          id: 'c$i',
          title: i == 0 ? 'needle title' : 'thread $i',
          messages:
              i == 0
                  ? const <Message>[
                    Message(text: 'needle body', role: MessageRole.user),
                  ]
                  : const <Message>[],
          updatedAtMs: i,
        ),
      );
    }

    final titles = await repo.searchTitles('needle');
    expect(titles.map((ConversationSummary s) => s.id), <String>['c0']);

    final hits = await repo.searchMessages('needle');
    expect(hits.map((SearchHit h) => h.conversationId), <String>['c0']);
  });

  test('searches titles and message text', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = _repo(db);
    await repo.save(_first());
    await repo.save(_second());

    final titles = await repo.searchTitles('alp');
    expect(titles.single.id, 'c1');

    final hits = await repo.searchMessages('hello');
    expect(hits.single.conversationId, 'c1');
    expect(hits.single.title, 'Alpha');
  });

  test(
    'a write failure is typed and does not corrupt the prior rows',
    () async {
      final directory = Directory.systemTemp.createTempSync('chatterbox-repo-');
      addTearDown(() => directory.deleteSync(recursive: true));
      final file = File('${directory.path}/chat.sqlite');

      final db = sql.AppDatabase(NativeDatabase(file));
      final repo = _repo(db);
      await repo.save(_first());
      await db.close();

      await expectLater(
        repo.appendMessage(
          'c1',
          const Message(text: 'should fail', role: MessageRole.user),
        ),
        throwsA(isA<StorageFailure>()),
      );

      final reopened = sql.AppDatabase(NativeDatabase(file));
      addTearDown(reopened.close);
      final reopenedRepo = _repo(reopened);
      final conversation = await reopenedRepo.load('c1');
      expect(conversation!.messages, hasLength(2));
      expect(conversation.messages.last.text, 'hi');
    },
  );
}
