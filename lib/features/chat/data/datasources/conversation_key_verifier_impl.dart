import 'dart:typed_data';

import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/core/domain/ports/conversation_key_verifier.dart';
import 'package:chat_ai_app/features/chat/data/datasources/conversation_envelope_reader.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether [key] can open at least one exact saved envelope.
///
/// No exact envelopes means there is nothing to contradict the candidate
/// (fresh/empty storage), so it is accepted. This is the single verification
/// used by both the pre-boot web gate and the recovery restore path.
bool conversationKeyOpens(
  SharedPreferences preferences,
  Uint8List key, {
  ConversationCipher Function(Uint8List)? cipherFactory,
}) {
  final ConversationCipher cipher = (cipherFactory ?? ConversationCipher.new)(
    key,
  );
  var sawExact = false;
  for (final String raw in ConversationEnvelopeReader(preferences).readAll()) {
    if (!cipher.isEnvelope(raw)) continue;
    sawExact = true;
    if (cipher.decryptRecord(raw) != null) return true;
  }
  return !sawExact;
}

/// Proves a candidate conversation key against the saved chat envelopes.
class ConversationKeyVerifierImpl implements ConversationKeyVerifier {
  ConversationKeyVerifierImpl(this._preferences, this._cipherFactory);

  final SharedPreferences _preferences;
  final ConversationCipher Function(Uint8List) _cipherFactory;

  @override
  bool opensWithKey(Uint8List key) =>
      conversationKeyOpens(_preferences, key, cipherFactory: _cipherFactory);
}
