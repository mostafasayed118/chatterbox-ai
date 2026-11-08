import 'dart:typed_data';

import 'package:chat_ai_app/app/di/repository_conversation_store.dart';
import 'package:chat_ai_app/core/storage/data/crypto/field_cipher_impl.dart';
import 'package:chat_ai_app/core/storage/data/database/app_database.dart'
    as sql;
import 'package:chat_ai_app/features/chat/data/repositories/conversation_repository_impl.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/sqlite_test_bootstrap.dart';
import '../../helpers/fake_conversation_repository.dart';

const Conversation _first = Conversation(
  id: 'c1',
  title: 'One',
  messages: <Message>[Message(text: 'one', role: MessageRole.user)],
  updatedAtMs: 100,
);

const Conversation _second = Conversation(
  id: 'c2',
  title: 'Two',
  messages: <Message>[Message(text: 'two', role: MessageRole.user)],
  updatedAtMs: 200,
);

void main() {
  setUpAll(configureSqliteForTests);

  test('writes only the thread that changed', () async {
    final repository = FakeConversationRepository(0);
    final store = RepositoryConversationStore(
      repository,
      initialConversations: const <Conversation>[_first, _second],
    );

    expect(await store.saveAll(const <Conversation>[_first, _second]), isTrue);
    expect(
      repository.saved,
      isEmpty,
      reason: 'an unchanged snapshot must not touch the disk',
    );

    final renamed = _first.copyWith(title: 'Uno');
    expect(await store.saveAll(<Conversation>[renamed, _second]), isTrue);
    expect(repository.saved.map((Conversation c) => c.id), <String>['c1']);

    expect(await store.saveAll(const <Conversation>[_first]), isTrue);
    expect(repository.deleted, <String>['c2']);
  });

  test('a removed thread is deleted from the repository', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repository = ConversationRepositoryImpl(
      database: db,
      cipher: FieldCipherImpl(
        Uint8List.fromList(<int>[for (var i = 0; i < 32; i++) i]),
      ),
    );
    final store = RepositoryConversationStore(
      repository,
      initialConversations: const <Conversation>[],
    );

    expect(await store.saveAll(const <Conversation>[_first, _second]), isTrue);
    expect(await store.saveAll(const <Conversation>[_first]), isTrue);

    final persisted = await repository.loadAll();
    expect(persisted.map((Conversation c) => c.id), <String>['c1']);
  });

  test('saving an empty list clears every persisted thread', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repository = ConversationRepositoryImpl(
      database: db,
      cipher: FieldCipherImpl(
        Uint8List.fromList(<int>[for (var i = 0; i < 32; i++) i]),
      ),
    );
    final store = RepositoryConversationStore(
      repository,
      initialConversations: const <Conversation>[],
    );

    await store.saveAll(const <Conversation>[_first, _second]);
    expect(await store.saveAll(const <Conversation>[]), isTrue);
    expect(await repository.loadAll(), isEmpty);
  });
}
