import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Counts failed conversation writes so the UI can surface them.
///
/// Persistence is fire-and-forget by design: the transcript stays usable even
/// when the disk write fails. This counter makes that failure visible instead
/// of silent; screens watch it and show one snackbar per failed write.
class PersistenceStatusNotifier extends Notifier<int> {
  @override
  int build() => 0;

  /// Records one failed durable write.
  void reportFailure() => state = state + 1;
}

/// Increments once for every failed conversation write.
final persistenceStatusProvider =
    NotifierProvider<PersistenceStatusNotifier, int>(
      PersistenceStatusNotifier.new,
    );

/// A pending conversation write. Await [done] for the durable result.
///
/// Deliberately not a bare `Future`: existing fire-and-forget call sites (the
/// composer's clear) must stay valid without an unawaited-future warning,
/// while every failure still lands in [persistenceStatusProvider].
class ChatWrite {
  const ChatWrite(this.done);

  final Future<bool> done;
}
