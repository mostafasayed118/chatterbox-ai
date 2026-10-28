import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';

/// Counts how many times the chat layer wrote the transcript to disk.
class CountingConversationStore extends PrefsConversationStore {
  CountingConversationStore(super.preferences);

  int saves = 0;

  @override
  Future<bool> saveAll(List<Conversation> conversations) {
    saves++;
    return super.saveAll(conversations);
  }
}

/// An in-memory store whose writes can be made to fail.
class ScriptedConversationStore implements ConversationStore {
  ScriptedConversationStore({this.saveResult = true, this.clearResult = true});

  bool saveResult;
  bool clearResult;
  int saveCalls = 0;
  int clearCalls = 0;
  final List<Conversation> saved = <Conversation>[];
  String? activeId;

  @override
  List<Conversation> loadAll() => List<Conversation>.of(saved);

  @override
  Future<bool> saveAll(List<Conversation> conversations) async {
    saveCalls++;
    if (saveResult) {
      saved
        ..clear()
        ..addAll(conversations);
    }
    return saveResult;
  }

  @override
  String? loadActiveId() => activeId;

  @override
  Future<bool> saveActiveId(String? id) async {
    activeId = id;
    return saveResult;
  }

  @override
  Future<bool> clear() async {
    clearCalls++;
    if (clearResult) {
      saved.clear();
      activeId = null;
    }
    return clearResult;
  }

  @override
  Future<bool> migrateToEncrypted() async => true;
}
