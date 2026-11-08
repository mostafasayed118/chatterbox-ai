import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/advanced_settings.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/advanced_settings_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/attachment.dart';
import 'package:chat_ai_app/features/chat/domain/entities/draft_attachment.dart';
import 'package:chat_ai_app/features/chat/domain/ports/speech_to_text_port.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart'
    show kMaxMessageChars;
import 'package:chat_ai_app/core/presentation/layout/app_layout.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/core/ui/feedback.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/draft_attachment_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/voice_input_controller.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/web_search_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/attachment_strip.dart';
import 'package:chat_ai_app/features/chat/domain/entities/chat_state.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

/// Hard cap on a single message, so a pasted novel cannot be sent.
const int kMaxComposerChars = kMaxMessageChars;

/// Clears the transcript only after the user confirms: the empty state was
/// reachable from one mis-tap on the trash icon.
Future<void> _confirmClear(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder:
        (dialogContext) => AlertDialog(
          title: Text(l10n.clearConversationConfirmTitle),
          content: Text(l10n.clearConversationConfirmBody),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(dialogContext).colorScheme.error,
              ),
              child: Text(l10n.clearConversation),
            ),
          ],
        ),
  );
  if (confirmed != true || !context.mounted) return;
  final bool cleared = await ref.read(chatProvider.notifier).clear().done;
  if (!context.mounted) return;
  showToast(
    context,
    cleared ? l10n.conversationCleared : l10n.persistenceFailed,
  );
}

/// Text field plus voice, attach, clear, stop and send controls.
class Composer extends ConsumerStatefulWidget {
  const Composer({super.key, required this.controller, required this.onSend});

  final TextEditingController controller;
  final Future<void> Function() onSend;

  @override
  ConsumerState<Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<Composer> {
  VoiceInputController? _voice;

  @override
  void dispose() {
    unawaited(_voice?.stop());
    super.dispose();
  }

  Future<void> _toggleVoice() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final SpeechToTextPort? port = ref.read(speechToTextProvider);
    if (port == null) {
      _snack(l10n.voiceUnavailable);
      return;
    }
    if (_voice?.isListening ?? false) {
      await _voice!.stop();
      if (mounted) setState(() {});
      return;
    }
    final VoiceInputController next = VoiceInputController(
      port: port,
      text: widget.controller,
      localeId: Localizations.localeOf(context).toLanguageTag(),
      onFinished: () {
        if (mounted) setState(() {});
      },
    );
    bool started;
    try {
      started = await next.start();
    } on Object {
      started = false;
    }
    if (!mounted) return;
    setState(() => _voice = started ? next : null);
    if (!started) _snack(l10n.voicePermissionDenied);
  }

  void _snack(String message) {
    if (!mounted) return;
    showToast(context, message);
  }

  @override
  Widget build(BuildContext context) {
    // Both app themes register ChatPalette.
    final palette = Theme.of(context).extension<ChatPalette>()!;
    final isSending = ref.watch(
      chatProvider.select((ChatState state) => state.isSending),
    );
    final isActiveSending = ref.watch(
      chatProvider.select((ChatState state) => state.isActiveSending),
    );
    final hasMessages = ref.watch(
      chatProvider.select((ChatState state) => state.messages.isNotEmpty),
    );
    final maxChars =
        ref.watch(advancedSettingsProvider).value?.maxInputChars ??
        kMaxMessageChars;
    final List<DraftEntry> drafts = ref.watch(draftAttachmentsProvider);
    final bool draftsReady = drafts.every((DraftEntry entry) => entry.isReady);

    return SafeArea(
      top: false,
      child: ContentWidth(
        // Matches the transcript column so the input sits under the answers
        // instead of stretching across a tablet.
        maxWidth: AppContentWidth.chat,
        alignment: Alignment.bottomCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AttachmentStrip(
              entries: drafts,
              onRemove:
                  (String id) =>
                      ref.read(draftAttachmentsProvider.notifier).remove(id),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(30),
                  color: palette.inputSurface,
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: palette.composerShadow,
                      blurRadius: 12,
                      spreadRadius: 0,
                    ),
                  ],
                ),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Expanded(
                      child: _ComposerField(
                        controller: widget.controller,
                        onSend: widget.onSend,
                        maxChars: maxChars,
                      ),
                    ),
                    _ComposerActions(
                      hasMessages: hasMessages,
                      isSending: isSending,
                      isActiveSending: isActiveSending,
                      canSend: draftsReady,
                      showVoice: ref.watch(speechToTextProvider) != null,
                      listening: _voice?.isListening ?? false,
                      onVoice: _toggleVoice,
                      onAttach: () => _showAttachSheet(context, ref),
                      onSend: widget.onSend,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ComposerField extends StatelessWidget {
  const _ComposerField({
    required this.controller,
    required this.onSend,
    required this.maxChars,
  });

  final TextEditingController controller;
  final Future<void> Function() onSend;
  final int maxChars;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final palette = Theme.of(context).extension<ChatPalette>()!;
    return Semantics(
      label: l10n.messageInput,
      child: TextField(
        controller: controller,
        minLines: 1,
        maxLines: 5,
        maxLength: maxChars,
        maxLengthEnforcement: MaxLengthEnforcement.enforced,
        textInputAction: TextInputAction.send,
        onSubmitted: (_) => onSend(),
        style: TextStyle(
          color: palette.onInputSurface,
          fontSize: FontSize.regular,
        ),
        decoration: InputDecoration(
          hintText: l10n.messageHint,
          // The hint must stay on one line: a wrapped hint used to clip.
          hintMaxLines: 1,
          hintStyle: TextStyle(
            color: palette.onInputSurfaceMuted,
            fontSize: FontSize.regular,
          ),
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          counterText: '',
        ),
      ),
    );
  }
}

Future<void> _showAttachSheet(BuildContext context, WidgetRef ref) async {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final bool? gallery = await showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: AppContentWidth.sheet),
    builder:
        (BuildContext sheetContext) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined),
                  title: Text(l10n.attachPhoto),
                  onTap: () => Navigator.of(sheetContext).pop(true),
                ),
                ListTile(
                  leading: const Icon(Icons.attach_file),
                  title: Text(l10n.attachFromFiles),
                  onTap: () => Navigator.of(sheetContext).pop(false),
                ),
              ],
            ),
          ),
        ),
  );
  if (gallery == null || !context.mounted) return;
  try {
    if (gallery) {
      await _pickImage(ref);
    } else {
      await _pickFile(ref);
    }
  } on Object {
    if (!context.mounted) return;
    showToast(context, l10n.attachmentsUnavailable);
  }
}

Future<void> _pickImage(WidgetRef ref) async {
  final XFile? picked = await ImagePicker().pickImage(
    source: ImageSource.gallery,
  );
  if (picked == null) return;
  final Uint8List bytes = await picked.readAsBytes();
  _addDraft(
    ref,
    name: picked.name,
    mime: picked.mimeType ?? _mimeFor(picked.name),
    kind: InputKind.image,
    bytes: bytes,
  );
}

Future<void> _pickFile(WidgetRef ref) async {
  final FilePickerResult? result = await FilePicker.pickFiles(withData: false);
  if (result == null || result.files.isEmpty) return;
  final PlatformFile file = result.files.first;
  final AdvancedSettings limits = await ref.read(
    advancedSettingsProvider.future,
  );
  if (file.size > limits.maxAttachmentBytes) {
    // Reject before reading the bytes: a huge file must not be loaded first.
    ref
        .read(draftAttachmentsProvider.notifier)
        .addRejected(
          id: const Uuid().v4(),
          name: file.name,
          mime: _mimeFor(file.name),
          kind: _kindFor(file.name),
        );
    return;
  }
  final Uint8List bytes = await file.xFile.readAsBytes();
  _addDraft(
    ref,
    name: file.name,
    mime: _mimeFor(file.name),
    kind: _kindFor(file.name),
    bytes: bytes,
  );
}

void _addDraft(
  WidgetRef ref, {
  required String name,
  required String mime,
  required InputKind kind,
  required Uint8List bytes,
}) {
  unawaited(
    ref
        .read(draftAttachmentsProvider.notifier)
        .add(
          DraftAttachment(
            id: const Uuid().v4(),
            name: name,
            mime: mime,
            kind: kind,
            bytes: bytes,
          ),
        ),
  );
}

InputKind _kindFor(String name) {
  final String ext = _extension(name);
  if (_imageExtensions.contains(ext)) return InputKind.image;
  if (ext == 'pdf') return InputKind.pdf;
  if (_textExtensions.contains(ext)) return InputKind.text;
  if (_audioExtensions.contains(ext)) return InputKind.audio;
  if (_videoExtensions.contains(ext)) return InputKind.video;
  return InputKind.file;
}

String _mimeFor(String name) {
  final String ext = _extension(name);
  if (ext == 'pdf') return 'application/pdf';
  if (ext == 'png') return 'image/png';
  if (ext == 'gif') return 'image/gif';
  if (ext == 'webp') return 'image/webp';
  if (_imageExtensions.contains(ext)) return 'image/jpeg';
  if (_audioExtensions.contains(ext)) return 'audio/mpeg';
  if (_videoExtensions.contains(ext)) return 'video/mp4';
  if (_textExtensions.contains(ext)) return 'text/plain';
  return 'application/octet-stream';
}

String _extension(String name) {
  final int dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
}

const Set<String> _imageExtensions = <String>{
  'jpg',
  'jpeg',
  'png',
  'gif',
  'webp',
  'heic',
  'heif',
  'bmp',
};

const Set<String> _textExtensions = <String>{
  'txt',
  'md',
  'csv',
  'json',
  'dart',
  'py',
  'js',
  'ts',
  'html',
  'css',
  'sql',
  'yaml',
  'yml',
  'xml',
  'log',
  'sh',
  'kt',
  'java',
  'c',
  'h',
  'cpp',
  'swift',
  'rs',
  'go',
  'php',
  'rb',
};

const Set<String> _audioExtensions = <String>{'mp3', 'm4a', 'wav', 'ogg'};
const Set<String> _videoExtensions = <String>{'mp4', 'mov', 'mkv', 'webm'};

class _ComposerActions extends ConsumerWidget {
  const _ComposerActions({
    required this.hasMessages,
    required this.isSending,
    required this.isActiveSending,
    required this.canSend,
    required this.showVoice,
    required this.listening,
    required this.onVoice,
    required this.onAttach,
    required this.onSend,
  });

  final bool hasMessages;
  final bool isSending;
  final bool isActiveSending;
  final bool canSend;
  final bool showVoice;
  final bool listening;
  final VoidCallback onVoice;
  final VoidCallback onAttach;
  final Future<void> Function() onSend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    // The single global request may belong to another thread. The composer
    // must then say so: a disabled button with a bright send arrow reads as a
    // frozen app.
    final bool backgroundSending = isSending && !isActiveSending;
    final bool webSearch = ref.watch(webSearchEnabledProvider);
    final bool searchConfigured = ref.watch(webSearchConfiguredProvider);

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        if (showVoice)
          Semantics(
            label: listening ? l10n.voiceStop : l10n.voiceStart,
            child: IconButton(
              tooltip: listening ? l10n.voiceStop : l10n.voiceStart,
              onPressed: onVoice,
              icon: Icon(
                listening ? Icons.stop_circle_outlined : Icons.mic_none,
                color: listening ? colors.error : null,
              ),
            ),
          ),
        Semantics(
          label: l10n.webSearch,
          child: IconButton(
            tooltip: l10n.webSearch,
            isSelected: searchConfigured && webSearch,
            onPressed: () async {
              if (!searchConfigured) {
                showToast(context, l10n.webSearchNeedsKey);
                return;
              }
              final bool saved = await ref
                  .read(webSearchEnabledProvider.notifier)
                  .setEnabled(!webSearch);
              if (!saved && context.mounted) {
                showToast(context, l10n.persistenceFailed);
              }
            },
            icon: Icon(
              searchConfigured && webSearch
                  ? Icons.travel_explore
                  : Icons.travel_explore_outlined,
              color: searchConfigured && webSearch ? colors.primary : null,
            ),
          ),
        ),
        Semantics(
          label: l10n.attachFile,
          child: IconButton(
            tooltip: l10n.attachFile,
            onPressed: onAttach,
            icon: const Icon(Icons.attach_file),
          ),
        ),
        Semantics(
          label: l10n.clearConversation,
          child: IconButton(
            tooltip: l10n.clearConversation,
            onPressed: hasMessages ? () => _confirmClear(context, ref) : null,
            // Red only when the action is available; the disabled tint
            // otherwise so an empty thread does not advertise a red control.
            icon: Icon(
              Icons.cleaning_services_rounded,
              color: hasMessages ? colors.error : null,
            ),
          ),
        ),
        if (isActiveSending)
          Semantics(
            label: l10n.stopGenerating,
            child: IconButton(
              tooltip: l10n.stopGenerating,
              // 48x48 minimum tap target (house rule).
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: () => ref.read(chatProvider.notifier).stop(),
              icon: Icon(Icons.stop_circle_outlined, color: colors.primary),
            ),
          ),
        Semantics(
          label:
              backgroundSending
                  ? l10n.generatingInAnotherChat
                  : l10n.sendMessage,
          child: IconButton(
            tooltip:
                backgroundSending
                    ? l10n.generatingInAnotherChat
                    : l10n.sendMessage,
            onPressed: isSending || !canSend ? null : () => onSend(),
            icon:
                isActiveSending
                    ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          colors.primary,
                        ),
                      ),
                    )
                    : Icon(
                      Icons.send,
                      // Leaving the colour to the button lets the disabled
                      // (background-request) state dim the arrow.
                      color: backgroundSending ? null : colors.primary,
                    ),
          ),
        ),
      ],
    );
  }
}
