import 'dart:typed_data';

import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';

/// The web has no platform keychain, so a reset must not touch one.
class WebResetKeyStore implements ConversationKeyStore {
  const WebResetKeyStore();

  @override
  Future<ConversationKey> loadOrCreate({required bool encryptedDataExists}) {
    throw UnsupportedError('The web has no platform conversation key store.');
  }

  @override
  Future<void> restoreKey(Uint8List key) async {}

  @override
  Future<void> deleteKey() async {}
}
