import 'package:chat_ai_app/core/utils/debug_log.dart';

/// Result of reading the API key.
///
/// A null value from a broken keychain used to be indistinguishable from a
/// first launch. Callers that write (the legacy migration) must know the
/// difference so they never overwrite a key they simply could not read.
class KeyReadResult {
  const KeyReadResult._({this.value, this.failed = false});

  /// The stored value, or null when the key is absent.
  const KeyReadResult.present(String value) : this._(value: value);

  /// No key is stored.
  const KeyReadResult.missing() : this._();

  /// The store could not answer; the value is unknown, not empty.
  const KeyReadResult.failed() : this._(failed: true);

  final String? value;

  /// True when the read itself failed rather than returning no value.
  final bool failed;
}

/// Storage for the API key.
///
/// Kept behind an interface so tests can inject an in-memory implementation
/// and so the platform channel is never touched in a widget test.
abstract class KeyStore {
  /// Whether values written here live only for the current process.
  ///
  /// The UI must not promise a restart-safe save for a session-only store.
  bool get isSessionOnly => false;

  Future<String?> read();

  /// Reads the key while preserving the difference between "missing" and
  /// "the store failed".
  Future<KeyReadResult> readWithStatus() async {
    try {
      final String? value = await read();
      return value == null
          ? const KeyReadResult.missing()
          : KeyReadResult.present(value);
    } catch (error, stackTrace) {
      debugLog('Secure key read failed', error, stackTrace);
      return const KeyReadResult.failed();
    }
  }

  /// Writes [value]; returns `false` when the platform store rejected it so
  /// the caller can keep a fallback copy instead of silently losing the key.
  Future<bool> write(String value);

  /// Removes the stored key; returns `false` when the platform store could not
  /// confirm the deletion, so a caller can tell a real wipe from a failed one.
  Future<bool> delete();
}
