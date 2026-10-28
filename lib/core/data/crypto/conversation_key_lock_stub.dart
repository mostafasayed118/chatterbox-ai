import 'conversation_key_lock_contract.dart';

class _NoopConversationKeyLock implements ConversationKeyLock {
  const _NoopConversationKeyLock();

  @override
  Future<T> run<T>(Future<T> Function() action) => action();
}

/// Web has no shared filesystem; encryption is disabled there by design.
ConversationKeyLock createConversationKeyLock() =>
    const _NoopConversationKeyLock();
