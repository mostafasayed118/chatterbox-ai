import 'conversation_key_lock_contract.dart';
import 'conversation_key_lock_stub.dart'
    if (dart.library.io) 'conversation_key_lock_io.dart'
    as platform;

export 'conversation_key_lock_contract.dart';

/// Returns the platform lock used around secure-storage key resolution.
ConversationKeyLock createConversationKeyLock() =>
    platform.createConversationKeyLock();
