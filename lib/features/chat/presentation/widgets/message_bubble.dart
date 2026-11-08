import 'package:chat_ai_app/features/chat/domain/entities/attachment.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/answer_parts.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/code_block.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/message_actions.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/message_direction.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/retry_button.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

/// Bubble markdown sheets, keyed by brightness and foreground, so a visible
/// bubble does not rebuild the whole sheet on every frame.
final Map<({Brightness brightness, Color foreground}), MarkdownStyleSheet>
_markdownStyleSheets =
    <({Brightness brightness, Color foreground}), MarkdownStyleSheet>{};

@visibleForTesting
MarkdownStyleSheet markdownStyleFor(ThemeData theme, Color foreground) {
  return _markdownStyleSheets.putIfAbsent(
    (brightness: theme.brightness, foreground: foreground),
    () {
      return MarkdownStyleSheet.fromTheme(theme).copyWith(
        p: TextStyle(fontSize: FontSize.small, color: foreground),
        code: TextStyle(
          fontSize: FontSize.extraSmall,
          backgroundColor: foreground.withValues(alpha: 0.12),
          color: foreground,
        ),
        codeblockDecoration: BoxDecoration(
          color: foreground.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(8),
        ),
        blockquoteDecoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: foreground.withValues(alpha: 0.4),
              width: 3,
            ),
          ),
        ),
        // The package only wraps a table in a horizontal scroll view when the
        // columns are intrinsic or fixed. With the default flex columns a wide
        // table squeezes every cell into the bubble width and turns into a
        // screen-tall block; intrinsic columns keep the rows readable and let
        // the table scroll sideways instead.
        tableColumnWidth: const IntrinsicColumnWidth(),
        tablePadding: const EdgeInsets.symmetric(vertical: 4),
      );
    },
  );
}

/// One saved turn. Assistant answers render markdown; user turns stay plain.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    this.isLastAssistant = false,
    this.isLastUser = false,
    this.onRegenerate,
    this.onEdit,
  });

  final Message message;

  /// Whether this is the newest answer - only it may be retried or regenerated.
  final bool isLastAssistant;

  /// Whether this is the newest user turn - only it may be edited. A finished
  /// thread ends with an assistant answer, so this is normally not the bubble
  /// at the bottom.
  final bool isLastUser;

  /// Regenerates the newest answer; null disables the action.
  final VoidCallback? onRegenerate;

  /// Rewrites the newest user turn; null hides the action.
  final ValueChanged<String>? onEdit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Both app themes register ChatPalette.
    final palette = Theme.of(context).extension<ChatPalette>()!;
    final isUser = message.isUser;

    final Color background;
    final Color foreground;
    if (isUser) {
      background = palette.userBubble;
      foreground = palette.onUserBubble;
    } else if (message.isError) {
      background = palette.errorSurface;
      foreground = palette.onErrorSurface;
    } else {
      background = palette.assistantBubble;
      foreground = palette.onAssistantBubble;
    }

    final String reasoning = (message.reasoning ?? '').trim();
    // The bubble's placement follows the UI language; its content follows the
    // message, so a short English answer is not flushed to the RTL edge.
    final TextDirection contentDirection = messageTextDirection(
      message.text,
      Directionality.of(context),
    );

    return Semantics(
      label:
          isUser
              ? l10n.youSaid
              : (message.isError ? l10n.errorLabel : l10n.aiSaid),
      child: AnswerBubbleFrame(
        outgoing: isUser,
        background: background,
        child: Directionality(
          textDirection: contentDirection,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (!isUser && reasoning.isNotEmpty) ...[
                ReasoningPanel(text: reasoning),
                const SizedBox(height: 6),
              ],
              if (isUser || message.isError)
                _MessageText(
                  message: message,
                  foreground: foreground,
                  isUser: isUser,
                )
              else
                _AnswerBody(message: message, foreground: foreground),
              if (!isUser && !message.isError && message.truncated)
                _TruncatedNotice(color: palette.onAssistantBubbleMuted),
              if (!isUser && message.text.trim().isNotEmpty)
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    CopyAnswerButton(
                      text: message.text,
                      foreground: foreground,
                    ),
                    if (isLastAssistant && !message.isError)
                      RegenerateButton(
                        foreground: foreground,
                        onPressed: onRegenerate,
                      ),
                  ],
                ),
              if (message.isError && isLastAssistant)
                // Settings is where a missing or rejected key gets fixed, so
                // those failures offer it beside Retry. Any other failure keeps
                // the single retry action.
                Wrap(
                  spacing: 4,
                  // The two actions stack at 320dp x 2.0; without a run gap the
                  // second row touches the first.
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    RetryButton(foreground: foreground),
                    if (message.errorCode == ChatErrorCode.notConfigured ||
                        message.errorCode == ChatErrorCode.unauthorized)
                      OpenSettingsButton(foreground: foreground),
                  ],
                ),
              // Editing is only offered when it can actually run: while a
              // request holds the slot the control would be a disabled decoration
              // that widens an outgoing bubble.
              if (isUser && message.attachments.isNotEmpty)
                _MessageAttachments(
                  attachments: message.attachments,
                  foreground: foreground,
                ),
              if (isUser && isLastUser && onEdit != null)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: EditMessageButton(
                    text: message.text,
                    foreground: foreground,
                    onSubmit: onEdit!,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageText extends StatelessWidget {
  const _MessageText({
    required this.message,
    required this.foreground,
    required this.isUser,
  });

  final Message message;
  final Color foreground;
  final bool isUser;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // App-generated failures are tagged with a code because the chat layer has
    // no BuildContext; provider text is passed through as-is.
    final String text = switch (message.errorCode) {
      ChatErrorCode.reasoningBudget => l10n.errorReasoningBudget,
      ChatErrorCode.notConfigured => l10n.errorNotConfigured,
      ChatErrorCode.network => l10n.errorNetwork,
      ChatErrorCode.unauthorized => l10n.errorUnauthorized,
      ChatErrorCode.rateLimited => l10n.errorRateLimited,
      ChatErrorCode.outOfCredits => l10n.errorOutOfCredits,
      ChatErrorCode.timeout => l10n.errorTimeout,
      ChatErrorCode.contextLength => l10n.errorContextLength,
      ChatErrorCode.contentFilter => l10n.errorContentFilter,
      ChatErrorCode.invalidRequest => l10n.errorInvalidRequest,
      ChatErrorCode.server => l10n.errorServer,
      ChatErrorCode.unknown => l10n.errorUnknown,
      null => message.text,
    };
    return Directionality(
      textDirection: messageTextDirection(text, Directionality.of(context)),
      child: Text(
        text,
        style: TextStyle(
          fontSize: FontSize.small,
          fontWeight: isUser ? FontWeight.w600 : FontWeight.w400,
          color: foreground,
        ),
      ),
    );
  }
}

class _AnswerBody extends StatelessWidget {
  const _AnswerBody({required this.message, required this.foreground});

  final Message message;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final palette = Theme.of(context).extension<ChatPalette>()!;
    return Directionality(
      textDirection: messageTextDirection(
        message.text,
        Directionality.of(context),
      ),
      child: MarkdownBody(
        data: message.text,
        selectable: true,
        // Fenced blocks are forced LTR: an RTL layout would otherwise reorder
        // operators and punctuation.
        builders: <String, MarkdownElementBuilder>{
          'pre': LtrCodeBlockBuilder(foreground: foreground),
        },
        // None of the provider's content is trusted enough to fetch an
        // arbitrary URL or read a local file from a markdown image.
        imageBuilder: (uri, title, alt) {
          final String label = (alt ?? '').trim();
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              label.isEmpty ? l10n.imageNotShown : label,
              style: TextStyle(
                fontSize: FontSize.tiny,
                fontStyle: FontStyle.italic,
                color: palette.onAssistantBubbleMuted,
              ),
            ),
          );
        },
        styleSheet: markdownStyleFor(Theme.of(context), foreground),
      ),
    );
  }
}

class _TruncatedNotice extends StatelessWidget {
  const _TruncatedNotice({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        l10n.answerTruncated,
        style: TextStyle(
          fontSize: FontSize.micro,
          fontStyle: FontStyle.italic,
          color: color,
        ),
      ),
    );
  }
}

/// The files a user turn carried, with the conversion provenance when the app
/// had to translate them for the model.
class _MessageAttachments extends StatelessWidget {
  const _MessageAttachments({
    required this.attachments,
    required this.foreground,
  });

  final List<Attachment> attachments;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: <Widget>[
          for (final Attachment attachment in attachments)
            Container(
              constraints: const BoxConstraints(maxWidth: 240),
              padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 8, 4),
              decoration: BoxDecoration(
                border: Border.all(color: foreground.withValues(alpha: 0.35)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(_icon(attachment.kind), size: 14, color: foreground),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          attachment.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: foreground,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_provenance(l10n, attachment.provenance)
                      case final String label)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 18),
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall?.copyWith(
                          color: foreground.withValues(alpha: 0.75),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static IconData _icon(InputKind kind) => switch (kind) {
    InputKind.image => Icons.image_outlined,
    InputKind.pdf => Icons.picture_as_pdf_outlined,
    InputKind.text => Icons.description_outlined,
    InputKind.audio => Icons.audio_file_outlined,
    InputKind.video => Icons.video_file_outlined,
    InputKind.file => Icons.attach_file,
  };

  static String? _provenance(
    AppLocalizations l10n,
    AttachmentProvenance provenance,
  ) => switch (provenance) {
    AttachmentProvenance.native => null,
    AttachmentProvenance.visionModel => l10n.attachmentProvenanceVision,
    AttachmentProvenance.ocr => l10n.attachmentProvenanceOcr,
    AttachmentProvenance.transcript => l10n.attachmentProvenanceTranscript,
    AttachmentProvenance.frames => l10n.attachmentProvenanceFrames,
  };
}
