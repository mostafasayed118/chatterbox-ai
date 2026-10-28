import 'dart:typed_data';

/// Proves a candidate conversation key against the saved history.
///
/// Recovery holds a key unwrapped from the user's code but cannot read chat
/// storage: the implementation lives with the chat envelopes.
abstract interface class ConversationKeyVerifier {
  /// Whether [key] can open the saved history.
  ///
  /// True when any exact envelope opens, or when no exact envelope exists yet
  /// (fresh storage has nothing to contradict the candidate).
  bool opensWithKey(Uint8List key);
}
