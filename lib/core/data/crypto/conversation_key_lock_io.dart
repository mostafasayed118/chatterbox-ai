import 'dart:io';

import 'conversation_key_lock_contract.dart';

/// How long a launch waits for another process to finish key resolution.
const Duration conversationKeyLockTimeout = Duration(seconds: 5);

class _FileConversationKeyLock implements ConversationKeyLock {
  const _FileConversationKeyLock();

  @override
  Future<T> run<T>(Future<T> Function() action) async {
    final path =
        '${Directory.systemTemp.path}${Platform.pathSeparator}'
        'chatterbox_conversation_key.lock';
    RandomAccessFile? handle;
    try {
      handle = await File(path).open(mode: FileMode.append);
      await handle
          .lock(FileLock.blockingExclusive)
          .timeout(conversationKeyLockTimeout);
      return await action();
    } finally {
      if (handle != null) {
        try {
          await handle.unlock();
        } on Object {
          // The lock may not have been granted before a timeout.
        }
        try {
          await handle.close();
        } on Object {
          // The handle may already be unusable after a failed lock.
        }
      }
    }
  }
}

ConversationKeyLock createConversationKeyLock() =>
    const _FileConversationKeyLock();
