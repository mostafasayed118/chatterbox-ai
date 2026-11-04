import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Reads the stored conversation records out of preferences.
///
/// The preference keys belong to the chat store, so every caller that needs to
/// inspect envelopes (recovery, the pre-boot web gate) goes through here
/// instead of scanning the key prefix itself.
class ConversationEnvelopeReader {
  const ConversationEnvelopeReader(this._preferences);

  final SharedPreferences _preferences;

  /// Every stored record string: one per conversation plus the legacy blob.
  List<String> readAll() {
    final records = <String>[
      for (final String name in _preferences.getKeys().toList())
        if (name.startsWith(ConversationStore.conversationKeyPrefix))
          ..._stringAt(name),
    ];
    records.addAll(_stringAt(ConversationStore.conversationsKey));
    records.addAll(_stringAt(ConversationStore.keyCheckKey));
    return records;
  }

  /// Whether any conversation record (or the legacy blob) is already an
  /// encryption envelope.
  ///
  /// A missing key with this true must never generate a replacement that
  /// strands the saved history.
  bool hasEncryptedRecords() {
    for (final String raw in readAll()) {
      if (ConversationCipher.looksLikeEnvelopeLike(raw)) return true;
    }
    return false;
  }

  /// The value at [name] when it is a string; a wrong-typed value is ignored.
  List<String> _stringAt(String name) {
    final Object? value = _preferences.get(name);
    return value is String ? <String>[value] : const <String>[];
  }
}
