import 'dart:async';

/// A cross-process mutual exclusion guard around conversation key resolution.
abstract interface class ConversationKeyLock {
  /// Runs [action] while holding the lock.
  Future<T> run<T>(Future<T> Function() action);
}

/// An in-process lock for hosts and tests that cannot use a file lock.
class MemoryConversationKeyLock implements ConversationKeyLock {
  Future<void> _tail = Future<void>.value();

  @override
  Future<T> run<T>(Future<T> Function() action) async {
    final previous = _tail;
    final gate = Completer<void>();
    _tail = gate.future;
    await previous;
    try {
      return await action();
    } finally {
      gate.complete();
    }
  }
}
