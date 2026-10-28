import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Clipboard writes behind an interface so widget tests never touch a
/// platform channel.
abstract interface class ClipboardService {
  /// Writes [text] and reports whether the platform accepted it.
  Future<bool> setText(String text);
}

/// Writes to the system clipboard.
class SystemClipboardService implements ClipboardService {
  const SystemClipboardService();

  @override
  Future<bool> setText(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      return true;
    } on PlatformException {
      // A denied or missing clipboard channel is a failed copy, not a crash.
      return false;
    }
  }
}

/// The clipboard the app uses; overridden at boot with the system adapter and
/// by tests with a fake.
final clipboardServiceProvider = Provider<ClipboardService>(
  (ref) =>
      throw UnimplementedError(
        'clipboardServiceProvider must be overridden in ProviderScope',
      ),
);
