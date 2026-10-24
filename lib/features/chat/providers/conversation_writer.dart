import 'dart:developer' as developer;

import 'package:chat_ai_app/core/storage/conversation.dart';
import 'package:chat_ai_app/core/storage/conversation_store.dart';
import 'package:chat_ai_app/core/utils/debug_log.dart';

/// A snapshot of what must be written to disk.
typedef ChatSnapshot = ({List<Conversation> conversations, String? activeId});

/// Release-visible signal that persistence failed.
///
/// `debugLog` is a no-op in release, so a lost write would otherwise leave no
/// trace at all. Fixed text only: no message bodies, keys or exception values.
void _logPersistenceFailure() {
  developer.log('conversation persistence failed', name: 'chat.persistence');
}

/// Coalesces conversation-list writes into one full-file save at a time.
class ConversationWriter {
  ConversationWriter(this._store);

  final ConversationStore _store;

  /// The in-flight disk write, if any. New saves reuse it instead of starting
  /// a second full-file write; [_saveQueued] asks it to write the latest state
  /// once more before it finishes.
  Future<void>? _saveInFlight;
  bool _saveQueued = false;

  /// Serializes disk writes: a call that arrives while a write is running
  /// queues one follow-up write of the latest state instead of starting a
  /// concurrent full-file write.
  Future<void> persistAsync(ChatSnapshot Function() read) {
    final inFlight = _saveInFlight;
    if (inFlight != null) {
      _saveQueued = true;
      return inFlight;
    }
    final save = _writeLatest(read);
    _saveInFlight = save;
    return save;
  }

  Future<void> _writeLatest(ChatSnapshot Function() read) async {
    try {
      do {
        _saveQueued = false;
        try {
          final snapshot = read();
          await _store.saveAll(snapshot.conversations);
          await _store.saveActiveId(snapshot.activeId);
        } catch (error, stackTrace) {
          // Losing the write must not take the chat down; the in-memory state
          // is still correct for this session.
          _logPersistenceFailure();
          debugLog('Conversation write failed', error, stackTrace);
        }
      } while (_saveQueued);
    } catch (error, stackTrace) {
      // A disposed provider must not surface an unhandled async error.
      _logPersistenceFailure();
      debugLog('Conversation writer failed', error, stackTrace);
    } finally {
      _saveInFlight = null;
    }
  }

  /// Writes only the active id; the transcripts are left untouched.
  ///
  /// Switching threads used to persist the full history just to change one
  /// value. Waiting for an in-flight write keeps the newest id last.
  Future<void> persistActiveId(String? id) async {
    final inFlight = _saveInFlight;
    if (inFlight != null) {
      try {
        await inFlight;
      } catch (_) {
        // The write already swallowed its own failures.
      }
    }
    try {
      await _store.saveActiveId(id);
    } catch (error, stackTrace) {
      // Same policy as a lost snapshot: keep the session usable.
      _logPersistenceFailure();
      debugLog('Active conversation write failed', error, stackTrace);
    }
  }

  /// Deletes every stored thread, then writes [read]'s fresh snapshot once.
  ///
  /// The in-flight save is awaited first: it could otherwise land after the
  /// clear and resurrect a history the user asked to delete.
  Future<void> clearAll(ChatSnapshot Function() read) async {
    final inFlight = _saveInFlight;
    if (inFlight != null) {
      try {
        await inFlight;
      } catch (_) {
        // Its failure is already handled inside _writeLatest.
      }
    }
    _saveQueued = false;
    final clearing = _clearThenWrite(read);
    _saveInFlight = clearing;
    try {
      await clearing;
    } finally {
      if (identical(_saveInFlight, clearing)) _saveInFlight = null;
    }
  }

  Future<void> _clearThenWrite(ChatSnapshot Function() read) async {
    try {
      await _store.clear();
    } catch (error, stackTrace) {
      // A store that cannot clear must not block the fresh thread.
      _logPersistenceFailure();
      debugLog('Conversation clear failed', error, stackTrace);
    }
    try {
      // A save requested during the clear still lands, exactly once.
      do {
        _saveQueued = false;
        final snapshot = read();
        await _store.saveAll(snapshot.conversations);
        await _store.saveActiveId(snapshot.activeId);
      } while (_saveQueued);
    } catch (error, stackTrace) {
      // Losing the write must not take the chat down.
      _logPersistenceFailure();
      debugLog('Conversation write after clear failed', error, stackTrace);
    }
  }
}
