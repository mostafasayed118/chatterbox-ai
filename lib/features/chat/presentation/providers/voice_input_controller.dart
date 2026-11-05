import 'package:chat_ai_app/features/chat/domain/ports/speech_to_text_port.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Null unless the composition root installs a platform adapter.
final Provider<SpeechToTextPort?> speechToTextProvider =
    Provider<SpeechToTextPort?>((ref) => null);

/// Appends a dictation session to the composer text.
final class VoiceInputController {
  VoiceInputController({
    required this.port,
    required this.text,
    required this.localeId,
    this.onFinished,
  });

  final SpeechToTextPort port;
  final TextEditingController text;
  final String localeId;

  /// Called when the engine marks the result final (or the session stops).
  final VoidCallback? onFinished;

  bool _listening = false;
  bool _initialized = false;
  String _base = '';

  bool get isListening => _listening;

  /// Starts listening, or returns false when the engine/permission is absent.
  Future<bool> start() async {
    if (_listening) return true;
    if (!_initialized) {
      _initialized = await port.initialize();
    }
    if (!_initialized) return false;

    _base = text.text;
    _listening = true;
    try {
      await port.listen(localeId: localeId, onResult: _onResult);
      return true;
    } on Object {
      _listening = false;
      rethrow;
    }
  }

  Future<void> stop() async {
    if (!_listening) return;
    _listening = false;
    await port.stop();
  }

  void _onResult(String words, bool isFinal) {
    if (!_listening) return;
    final String separator = _base.isEmpty || _base.endsWith(' ') ? '' : ' ';
    final String next = '$_base$separator$words';
    text.text = next;
    text.selection = TextSelection.collapsed(offset: next.length);
    if (isFinal) {
      _listening = false;
      onFinished?.call();
    }
  }
}
