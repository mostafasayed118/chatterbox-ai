import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/chat/domain/ports/web_search_port.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The search backend.
///
/// Declared here, implemented in `data/`, and wired by `app/di` so
/// presentation never imports a concrete adapter.
final webSearchPortProvider = Provider<WebSearchPort>(
  (ref) =>
      throw UnimplementedError(
        'webSearchPortProvider must be overridden by the composition root',
      ),
);

/// Why the last send had no search results, so the UI can say which it was.
enum WebSearchNotice { failed, empty }

typedef WebSearchNoticeState = ({int seq, WebSearchNotice? notice});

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
