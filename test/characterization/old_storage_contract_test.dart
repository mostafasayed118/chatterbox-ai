import 'dart:typed_data';

import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the old prefs store round-trips encrypted threads', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final cipher = ConversationCipher(
      Uint8List.fromList(<int>[for (var i = 0; i < 32; i++) i]),
    );
    final store = PrefsConversationStore(prefs, cipher: cipher);

    const older = Conversation(
      id: 'older',
      messages: <Message>[
        Message(text: 'first', role: MessageRole.user),
        Message(text: 'answer', role: MessageRole.assistant),
      ],
      updatedAtMs: 100,
    );
    const newer = Conversation(
      id: 'newer',
      messages: <Message>[
        Message(text: 'second', role: MessageRole.user),
      ],
      updatedAtMs: 200,
    );

    expect(await store.saveAll(<Conversation>[older, newer]), isTrue);

    final loaded = store.loadAll();
    expect(loaded.map((Conversation c) => c.id), <String>['newer', 'older']);
    expect(loaded.last.messages.first.text, 'first');
    expect(loaded.last.messages.last.text, 'answer');

    expect(await store.saveActiveId('older'), isTrue);
    expect(store.loadActiveId(), 'older');

    expect(await store.clear(), isTrue);
    expect(store.loadAll(), isEmpty);
  });
}
