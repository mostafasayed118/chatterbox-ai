import 'package:chat_ai_app/features/chat/presentation/providers/persistence_status.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reports conversation persistence failures from the app root.
///
/// Listening at the root instead of on individual screens means a failure is
/// still surfaced while another route (settings, the model-picker popup, ...)
/// is on top, and it can never be shown twice by two mounted chat screens.
class PersistenceFailureListener extends ConsumerWidget {
  const PersistenceFailureListener({
    super.key,
    required this.child,
    this.messengerKey,
  });

  final Widget child;

  /// The app-level messenger, so the snackbar outlives whichever route is
  /// current. Falls back to the nearest messenger when omitted (tests).
  final GlobalKey<ScaffoldMessengerState>? messengerKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<int>(persistenceStatusProvider, (previous, next) {
      if (previous != null && next <= previous) return;
      final ScaffoldMessengerState? messenger =
          messengerKey?.currentState ?? ScaffoldMessenger.maybeOf(context);
      if (messenger == null) return;
      messenger
        ..removeCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).persistenceFailed),
          ),
        );
    });
    return child;
  }
}
