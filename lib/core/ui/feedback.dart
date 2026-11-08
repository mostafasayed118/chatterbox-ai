import 'package:flutter/material.dart';

/// How long a confirmation stays on screen before it dismisses itself.
const Duration kToastDuration = Duration(seconds: 3);

/// Shows one short floating confirmation.
///
/// A new toast replaces the visible one so rapid actions cannot queue up and
/// replay stale messages; failures use the same shape as successes, only the
/// text differs.
void showToast(BuildContext context, String message) {
  final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  showToastOn(messenger, message);
}

/// [showToast] for callers that only hold the app-level messenger.
void showToastOn(ScaffoldMessengerState messenger, String message) {
  messenger
    ..removeCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        duration: kToastDuration,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
      ),
    );
}
