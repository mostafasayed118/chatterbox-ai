import 'package:chat_ai_app/features/chat/domain/entities/attachment.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/draft_attachment_provider.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';

/// The picked files above the composer, with their preparation status.
class AttachmentStrip extends StatelessWidget {
  const AttachmentStrip({
    super.key,
    required this.entries,
    required this.onRemove,
  });

  final List<DraftEntry> entries;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox.shrink();
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final DraftEntry entry in entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: <Widget>[
                  Icon(_icon(entry.draft.kind), size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          entry.draft.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                        Text(
                          _status(l10n, entry),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color:
                                entry.status == DraftStatus.failed
                                    ? theme.colorScheme.error
                                    : theme.textTheme.labelSmall?.color,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (entry.status == DraftStatus.normalizing)
                    const Padding(
                      padding: EdgeInsets.all(8),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  else
                    IconButton(
                      tooltip: l10n.attachmentRemove,
                      onPressed: () => onRemove(entry.draft.id),
                      icon: const Icon(Icons.close, size: 18),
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

  static String _status(AppLocalizations l10n, DraftEntry entry) {
    if (entry.status == DraftStatus.normalizing) {
      return l10n.attachmentNormalizing;
    }
    if (entry.status == DraftStatus.ready) {
      return entry.result?.attachment.provenance ==
              AttachmentProvenance.visionModel
          ? l10n.attachmentDescribed
          : l10n.attachmentReady;
    }
    return switch (entry.error) {
      DraftError.unsupported => l10n.attachmentUnsupported,
      DraftError.tooLarge => l10n.attachmentTooLarge,
      DraftError.tooMany => l10n.attachmentTooMany,
      DraftError.totalTooLarge => l10n.attachmentTotalTooLarge,
      DraftError.emptyPdf => l10n.attachmentEmptyPdf,
      _ => l10n.attachmentFailed,
    };
  }
}
