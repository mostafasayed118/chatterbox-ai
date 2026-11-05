import 'package:chat_ai_app/core/ui/feedback.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/web_search_provider.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reports a send that went out without search results.
///
/// The send path has no BuildContext, so it bumps [webSearchNoticeProvider]
/// and this root listener turns that into one toast, whichever route is
/// current.
class WebSearchNoticeListener extends ConsumerWidget {
  const WebSearchNoticeListener({
    super.key,
    required this.child,
    this.messengerKey,
  });

  final Widget child;

  /// The app-level messenger, so the toast outlives the current route.
  final GlobalKey<ScaffoldMessengerState>? messengerKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<WebSearchNoticeState>(webSearchNoticeProvider, (previous, next) {
      if (previous != null && next.seq <= previous.seq) return;
      final WebSearchNotice? notice = next.notice;
      if (notice == null) return;
      final ScaffoldMessengerState? messenger =
          messengerKey?.currentState ?? ScaffoldMessenger.maybeOf(context);
      if (messenger == null) return;
      final l10n = AppLocalizations.of(context);
      showToastOn(
        messenger,
        notice == WebSearchNotice.failed
            ? l10n.webSearchFailed
            : l10n.webSearchEmpty,
      );
    });
    return child;
  }
}
