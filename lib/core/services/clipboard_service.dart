import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Clipboard writes behind an interface so widget tests never touch a
/// platform channel.
abstract interface class ClipboardService {
  Future<void> setText(String text);
}

/// Writes to the system clipboard.
class SystemClipboardService implements ClipboardService {
  const SystemClipboardService();

  @override
  Future<void> setText(String text) =>
      Clipboard.setData(ClipboardData(text: text));
}

/// The clipboard the app uses; tests override it with a fake.
final clipboardServiceProvider = Provider<ClipboardService>(
  (ref) => const SystemClipboardService(),
);
