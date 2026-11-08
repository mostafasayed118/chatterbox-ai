import 'package:chat_ai_app/core/domain/ports/key_store.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/chat/domain/ports/web_search_port.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Secure storage for the optional Brave Search key.
///
/// Kept separate from the model key: removing one credential must never touch
/// the other.
final webSearchKeyStoreProvider = Provider<KeyStore>(
  (ref) =>
      throw UnimplementedError(
        'webSearchKeyStoreProvider must be overridden by the composition root',
      ),
);

/// The search backend, or null while no Brave key is configured.
///
/// Implemented in `data/` and wired by `app/di`, so presentation never imports
/// a concrete adapter.
final webSearchPortProvider = Provider<WebSearchPort?>((ref) => null);

/// Why the last send had no search results, so the UI can say which it was.
enum WebSearchNotice { failed, empty }

typedef WebSearchNoticeState = ({int seq, WebSearchNotice? notice});

/// The Brave Search key, read from secure storage.
class WebSearchKeyNotifier extends AsyncNotifier<String> {
  @override
  Future<String> build() async {
    final KeyReadResult read =
        await ref.read(webSearchKeyStoreProvider).readWithStatus();
    return read.value?.trim() ?? '';
  }

  /// Saves [key] and reports whether the store confirmed the write.
  Future<bool> save(String key) async {
    final String trimmed = key.trim();
    final KeyStore store = ref.read(webSearchKeyStoreProvider);
    final bool written = await store.write(trimmed);
    final KeyReadResult stored =
        written ? await store.readWithStatus() : const KeyReadResult.missing();
    final bool ok = written && !stored.failed && stored.value == trimmed;
    if (ok) state = AsyncData<String>(trimmed);
    return ok;
  }

  /// Removes the key and switches search off with it.
  Future<bool> clear() async {
    final bool deleted = await ref.read(webSearchKeyStoreProvider).delete();
    if (!deleted) return false;
    state = const AsyncData<String>('');
    await ref.read(webSearchEnabledProvider.notifier).setEnabled(false);
    return true;
  }
}

final webSearchKeyProvider =
    AsyncNotifierProvider<WebSearchKeyNotifier, String>(
      WebSearchKeyNotifier.new,
    );

/// True once a key is stored, so the globe can toggle instead of explaining.
final webSearchConfiguredProvider = Provider<bool>((ref) {
  final String key = ref.watch(webSearchKeyProvider).valueOrNull ?? '';
  return key.trim().isNotEmpty;
});

/// Whether the composer's globe is on.
class WebSearchEnabledNotifier extends Notifier<bool> {
  static const String storageKey = 'chat.web_search_enabled';

  /// The last value the store confirmed, so a failed write rolls back to the
  /// truth instead of to an older toggle the user already changed.
  bool _committed = false;

  @override
  bool build() {
    _committed =
        ref.read(sharedPreferencesProvider).getBool(storageKey) ?? false;
    return _committed;
  }

  /// Returns whether the new value reached the store.
  Future<bool> setEnabled(bool value) async {
    state = value;
    var saved = false;
    try {
      saved = await ref
          .read(sharedPreferencesProvider)
          .setBool(storageKey, value);
    } on Object {
      saved = false;
    }
    if (saved) {
      _committed = value;
    } else {
      state = _committed;
    }
    return saved;
  }
}

final webSearchEnabledProvider =
    NotifierProvider<WebSearchEnabledNotifier, bool>(
      WebSearchEnabledNotifier.new,
    );

/// Bumped for every send whose search produced no results, so a root listener
/// can show one toast without the send path holding a BuildContext.
class WebSearchNoticeNotifier extends Notifier<WebSearchNoticeState> {
  @override
  WebSearchNoticeState build() => (seq: 0, notice: null);

  void report(WebSearchNotice notice) {
    state = (seq: state.seq + 1, notice: notice);
  }
}

final webSearchNoticeProvider =
    NotifierProvider<WebSearchNoticeNotifier, WebSearchNoticeState>(
      WebSearchNoticeNotifier.new,
    );
