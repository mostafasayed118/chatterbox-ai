import 'dart:async';

import 'package:chat_ai_app/core/chat/message.dart';
import 'package:chat_ai_app/core/storage/conversation.dart';
import 'package:chat_ai_app/core/storage/conversation_store.dart';
import 'package:chat_ai_app/features/chat/providers/conversation_writer.dart';
import 'package:flutter_test/flutter_test.dart';

/// A store whose writes can be held open and made to fail.
class _ScriptedStore implements ConversationStore {
  final List<List<Conversation>> saves = <List<Conversation>>[];
  bool saveAllResult = true;
  bool saveActiveResult = true;
  bool clearResult = true;
  int clearCalls = 0;
  String? activeId;
  Completer<void>? gate;

  @override
  List<Conversation> loadAll() => const <Conversation>[];

  @override
  Future<bool> saveAll(List<Conversation> conversations) async {
    saves.add(List<Conversation>.of(conversations));
    final Completer<void>? held = gate;
    if (held != null) await held.future;
    return saveAllResult;
  }

  @override
  String? loadActiveId() => activeId;

  @override
  Future<bool> saveActiveId(String? id) async {
    activeId = id;
    return saveActiveResult;
  }

  @override
  Future<bool> clear() async {
    clearCalls++;
    return clearResult;
  }

  @override
  Future<bool> migrateToEncrypted() async => true;
}

Conversation thread(String id, {int updatedAtMs = 1}) =>
    Conversation(id: id, messages: const <Message>[], updatedAtMs: updatedAtMs);

void main() {
  group('ConversationWriter coalescing', () {
    test('three overlapping saves collapse into the latest state', () async {
      final store = _ScriptedStore()..gate = Completer<void>();
      final writer = ConversationWriter(store);
      ChatSnapshot snapshot = (
        conversations: <Conversation>[thread('first')],
        activeId: 'first',
      );

      final Future<bool> inFlight = writer.persistAsync(() => snapshot);
      snapshot = (
        conversations: <Conversation>[thread('second')],
        activeId: 'second',
      );
      final Future<bool> second = writer.persistAsync(() => snapshot);
      snapshot = (
        conversations: <Conversation>[thread('third')],
        activeId: 'third',
      );
      final Future<bool> third = writer.persistAsync(() => snapshot);

      expect(store.saves, hasLength(1));
      store.gate!.complete();
      final List<bool> results = await Future.wait(<Future<bool>>[
        inFlight,
        second,
        third,
      ]);

      expect(results, <bool>[true, true, true]);
      expect(
        store.saves,
        hasLength(2),
        reason: 'one in-flight write plus one coalesced follow-up',
      );
      expect(store.saves.last.single.id, 'third');
      expect(store.activeId, 'third');
    });

    test('clearAll waits for the in-flight save before clearing', () async {
      final store = _ScriptedStore()..gate = Completer<void>();
      final writer = ConversationWriter(store);

      final Future<bool> inFlight = writer.persistAsync(
        () => (conversations: <Conversation>[thread('old')], activeId: 'old'),
      );
      final Future<bool> clearing = writer.clearAll(
        () => (
          conversations: <Conversation>[thread('fresh')],
          activeId: 'fresh',
        ),
      );

      expect(store.clearCalls, 0, reason: 'the clear must wait its turn');
      store.gate!.complete();
      expect(await inFlight, isTrue);
      expect(await clearing, isTrue);

      expect(store.clearCalls, 1);
      expect(store.saves.last.single.id, 'fresh');
      expect(store.activeId, 'fresh');
    });
  });

  group('ConversationWriter failure reporting', () {
    test('a failed save reports false', () async {
      final store = _ScriptedStore()..saveAllResult = false;
      final writer = ConversationWriter(store);

      final saved = await writer.persistAsync(
        () => (conversations: <Conversation>[thread('a')], activeId: 'a'),
      );

      expect(saved, isFalse);
    });

    test('a failed active-id write reports false', () async {
      final store = _ScriptedStore()..saveActiveResult = false;
      final writer = ConversationWriter(store);

      expect(await writer.persistActiveId('a'), isFalse);
    });

    test('a failed clear is reported even when the fresh save works', () async {
      final store = _ScriptedStore()..clearResult = false;
      final writer = ConversationWriter(store);

      final cleared = await writer.clearAll(
        () => (conversations: <Conversation>[thread('a')], activeId: 'a'),
      );

      expect(cleared, isFalse);
      expect(store.saves, hasLength(1));
    });
  });

  group('ConversationWriter failure notifications', () {
    test('two distinct failed writes notify twice', () async {
      final store = _ScriptedStore()..saveAllResult = false;
      final writer = ConversationWriter(store);
      var notifications = 0;
      writer.onWriteFailed = () => notifications++;

      final first = await writer.persistAsync(
        () => (conversations: <Conversation>[thread('a')], activeId: 'a'),
      );
      final second = await writer.persistAsync(
        () => (conversations: <Conversation>[thread('b')], activeId: 'b'),
      );

      expect(first, isFalse);
      expect(second, isFalse);
      expect(notifications, 2);
    });

    test('three callers joining one failed write notify once', () async {
      final store =
          _ScriptedStore()
            ..saveAllResult = false
            ..gate = Completer<void>();
      final writer = ConversationWriter(store);
      var notifications = 0;
      writer.onWriteFailed = () => notifications++;

      final first = writer.persistAsync(
        () => (conversations: <Conversation>[thread('a')], activeId: 'a'),
      );
      final second = writer.persistAsync(
        () => (conversations: <Conversation>[thread('b')], activeId: 'b'),
      );
      final third = writer.persistAsync(
        () => (conversations: <Conversation>[thread('c')], activeId: 'c'),
      );
      store.gate!.complete();

      expect(await Future.wait(<Future<bool>>[first, second, third]), <bool>[
        false,
        false,
        false,
      ]);
      expect(
        notifications,
        1,
        reason: 'one coalesced failure must not be reported per joiner',
      );
    });

    test('a failed clear notifies once', () async {
      final store = _ScriptedStore()..clearResult = false;
      final writer = ConversationWriter(store);
      var notifications = 0;
      writer.onWriteFailed = () => notifications++;

      final cleared = await writer.clearAll(
        () => (conversations: <Conversation>[thread('a')], activeId: 'a'),
      );

      expect(cleared, isFalse);
      expect(notifications, 1);
    });

    test('a successful write never notifies', () async {
      final store = _ScriptedStore();
      final writer = ConversationWriter(store);
      var notifications = 0;
      writer.onWriteFailed = () => notifications++;

      expect(
        await writer.persistAsync(
          () => (conversations: <Conversation>[thread('a')], activeId: 'a'),
        ),
        isTrue,
      );
      expect(notifications, 0);
    });
  });
}
