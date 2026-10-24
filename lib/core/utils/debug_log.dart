import 'dart:developer' as developer;

import 'package:flutter/foundation.dart' show kDebugMode;

/// Debug-only diagnostic sink for failures the UI deliberately swallows.
///
/// Pass a static label plus the caught error and stack trace only. Never pass
/// API keys, headers, message text or provider payloads.
void debugLog(String message, [Object? error, StackTrace? stackTrace]) {
  if (!kDebugMode) return;
  developer.log(
    message,
    name: 'chat_ai_app',
    error: error,
    stackTrace: stackTrace,
  );
}
