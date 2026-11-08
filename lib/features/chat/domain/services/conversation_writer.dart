import 'dart:developer' as developer;

import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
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
  /// once more before it finishes. Completes with whether the write succeeded.
  Future<bool>? _saveInFlight;
  bool _saveQueued = false;

  /// Notified exactly once per coalesced write that failed.
  ///
  /// A listener avoids the generation race where two distinct failed writes
  /// complete before a caller reads the counter, collapsing two reports into
  /// one. Multiple callers joining the same write still notify once.
  void Function()? onWriteFailed;

  /// Serializes disk writes: a call that arrives while a write is running
  /// queues one follow-up write of the latest state instead of starting a
  /// concurrent full-file write. Returns false when any queued or in-flight
  /// write failed.
  Future<bool> persistAsync(ChatSnapshot Function() read) {
    return _persist(read, partial: false);
  }

  /// Writes only the hydrated conversations, leaving omitted placeholders
  /// untouched, then applies any pending deletes.
  Future<bool> persistHydrated(ChatSnapshot Function() read) {
    return _persist(read, partial: true);
  }

  /// Queues [id] for deletion and flushes the pending writes.
  Future<bool> deletePersisted(String id, ChatSnapshot Function() read) {
    _pendingDeletes.add(id);
    return _persist(read, partial: true);
  }

  final Set<String> _pendingDeletes = <String>{};
  bool _partial = false;

  Future<bool> _persist(ChatSnapshot Function() read, {required bool partial}) {
    _partial = partial;
    final Future<bool>? inFlight = _saveInFlight;
    if (inFlight != null) {
      _saveQueued = true;
      return inFlight;
    }
    final save = _writeLatest(read);
    _saveInFlight = save;
    return save;
  }

  Future<bool> _writeLatest(ChatSnapshot Function() read) async {
    var written = true;
    try {
      do {
        _saveQueued = false;
        try {
          final snapshot = read();
          final PartialConversationStore? partialStore =
              _partial && _store is PartialConversationStore
                  ? _store as PartialConversationStore
                  : null;
          final bool saved =
              partialStore != null
                  ? await partialStore.saveHydrated(snapshot.conversations)
                  : await _store.saveAll(snapshot.conversations);
          final bool deletesSaved = await _applyPendingDeletes(partialStore);
          final bool activeSaved = await _store.saveActiveId(snapshot.activeId);
          if (!saved || !deletesSaved || !activeSaved) {
            written = false;
            _logPersistenceFailure();
          }
        } catch (error, stackTrace) {
          // Losing the write must not take the chat down; the in-memory state
          // is still correct for this session.
          written = false;
          _logPersistenceFailure();
          debugLog('Conversation write failed', error, stackTrace);
        }
      } while (_saveQueued);
    } catch (error, stackTrace) {
      // A disposed provider must not surface an unhandled async error.
      written = false;
      _logPersistenceFailure();
      debugLog('Conversation writer failed', error, stackTrace);
    } finally {
      _saveInFlight = null;
    }
    if (!written) onWriteFailed?.call();
    return written;
  }

  Future<bool> _applyPendingDeletes(PartialConversationStore? store) async {
    if (store == null || _pendingDeletes.isEmpty) {
      _pendingDeletes.clear();
      return true;
    }
    var ok = true;
    for (final id in _pendingDeletes.toList(growable: false)) {
      if (await store.deletePersisted(id)) {
        _pendingDeletes.remove(id);
      } else {
        ok = false;
      }
    }
    return ok;
  }

  /// Serializes active-id writes so the id the user picked last is the one that
  /// survives, even when an earlier platform write completes later.
  Future<bool> _activeIdTail = Future<bool>.value(true);

  /// Writes only the active id; the transcripts are left untouched.
  ///
  /// Switching threads used to persist the full history just to change one
  /// value. Calls are queued behind [persistActiveId]'s previous write: two
  /// rapid taps used to race two platform writes, and whichever completed last
  /// won, so the next launch could open the wrong thread.
  Future<bool> persistActiveId(String? id) {
    final Future<bool> next = _activeIdTail.then((_) => _writeActiveId(id));
    _activeIdTail = next.catchError((Object _) => false);
    return next;
  }

  Future<bool> _writeActiveId(String? id) async {
    final Future<bool>? inFlight = _saveInFlight;
    if (inFlight != null) {
      try {
        await inFlight;
      } catch (_) {
        // The write already swallowed its own failures.
      }
    }
    try {
      final bool written = await _store.saveActiveId(id);
      if (!written) _logPersistenceFailure();
      return written;
    } catch (error, stackTrace) {
      // Same policy as a lost snapshot: keep the session usable.
      _logPersistenceFailure();
      debugLog('Active conversation write failed', error, stackTrace);
      return false;
    }
  }

  /// Deletes every stored thread, then writes [read]'s fresh snapshot once.
  ///
  /// The in-flight save is awaited first: it could otherwise land after the
  /// clear and resurrect a history the user asked to delete. Returns false when
  /// the clear or the fresh write failed.
  Future<bool> clearAll(ChatSnapshot Function() read) async {
    _pendingDeletes.clear();
    _partial = false;
    final Future<bool>? inFlight = _saveInFlight;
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
      return await clearing;
    } finally {
      if (identical(_saveInFlight, clearing)) _saveInFlight = null;
    }
  }

  Future<bool> _clearThenWrite(ChatSnapshot Function() read) async {
    var written = true;
    try {
      final bool cleared = await _store.clear();
      if (!cleared) {
        written = false;
        _logPersistenceFailure();
      }
    } catch (error, stackTrace) {
      // A store that cannot clear must not block the fresh thread.
      written = false;
      _logPersistenceFailure();
      debugLog('Conversation clear failed', error, stackTrace);
    }
    try {
      // A save requested during the clear still lands, exactly once.
      do {
        _saveQueued = false;
        final snapshot = read();
        final bool saved = await _store.saveAll(snapshot.conversations);
        final bool activeSaved = await _store.saveActiveId(snapshot.activeId);
        if (!saved || !activeSaved) {
          written = false;
          _logPersistenceFailure();
        }
      } while (_saveQueued);
    } catch (error, stackTrace) {
      // Losing the write must not take the chat down.
      written = false;
      _logPersistenceFailure();
      debugLog('Conversation write after clear failed', error, stackTrace);
    }
    if (!written) onWriteFailed?.call();
    return written;
  }
}
