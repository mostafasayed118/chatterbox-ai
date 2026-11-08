import 'dart:async';
import 'dart:typed_data';

import 'package:chat_ai_app/core/ai/domain/advanced_settings.dart';
import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/advanced_settings_provider.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/effective_model_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/attachment.dart';
import 'package:chat_ai_app/features/chat/domain/entities/draft_attachment.dart';
import 'package:chat_ai_app/features/chat/domain/ports/attachment_blob_store.dart';
import 'package:chat_ai_app/features/chat/domain/services/attachment_normalizer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The normalizer used by the composer. The composition root replaces the
/// text-only default with the platform adapters.
final Provider<AttachmentNormalizer> attachmentNormalizerProvider =
    Provider<AttachmentNormalizer>((ref) => const AttachmentNormalizer());

/// Encrypted storage for original bytes; null on platforms without one.
final Provider<AttachmentBlobStore?> attachmentBlobStoreProvider =
    Provider<AttachmentBlobStore?>((ref) => null);

enum DraftStatus { normalizing, ready, failed }

enum DraftError {
  unsupported,
  tooLarge,
  tooMany,
  totalTooLarge,
  emptyPdf,
  unknown,
}

/// One picked file and where the pipeline is with it.
final class DraftEntry {
  const DraftEntry({
    required this.draft,
    required this.status,
    this.result,
    this.error,
  });

  final DraftAttachment draft;
  final DraftStatus status;
  final NormalizedAttachment? result;
  final DraftError? error;

  bool get isReady => status == DraftStatus.ready;
}

/// Drafts for the next message, normalized as soon as they are picked.
class DraftAttachmentsNotifier extends Notifier<List<DraftEntry>> {
  @override
  List<DraftEntry> build() => const <DraftEntry>[];

  Future<void> add(DraftAttachment draft) async {
    state = <DraftEntry>[
      ...state,
      DraftEntry(draft: draft, status: DraftStatus.normalizing),
    ];
    try {
      final AdvancedSettings limits = await ref.read(
        advancedSettingsProvider.future,
      );
      final int totalBytes = state.fold<int>(
        0,
        (int sum, DraftEntry entry) => sum + entry.draft.sizeBytes,
      );
      if (state.length > limits.attachmentsPerMessage) {
        _replace(draft.id, DraftStatus.failed, error: DraftError.tooMany);
        return;
      }
      if (totalBytes > limits.totalAttachmentBytes) {
        _replace(draft.id, DraftStatus.failed, error: DraftError.totalTooLarge);
        return;
      }
      final String modelId = ref.read(effectiveModelProvider);
      List<AiModel> models = const <AiModel>[];
      try {
        models = await ref.read(aiModelsProvider.future);
      } on Object {
        // A failed catalog fetch falls back to the known metadata below.
      }
      final bool supportsVision = _model(models, modelId).supportsVision;
      final String? fallbackId = _firstVisionModel(models);
      final NormalizedAttachment result = await ref
          .read(attachmentNormalizerProvider)
          .normalize(
            draft,
            limits: limits,
            supportsVision: supportsVision,
            visionModelId: fallbackId,
          );
      _replace(
        draft.id,
        DraftStatus.ready,
        result: await _persistOriginal(draft.id, result),
      );
    } on Object catch (error) {
      _replace(draft.id, DraftStatus.failed, error: _reason(error));
    }
  }

  /// Writes the encrypted original so the attachment survives a reload.
  Future<NormalizedAttachment> _persistOriginal(
    String id,
    NormalizedAttachment result,
  ) async {
    if (result is! ImageAttachment) return result;
    // The user may have removed the draft while it was being prepared.
    if (!_contains(id)) return result;
    final AttachmentBlobStore? store = ref.read(attachmentBlobStoreProvider);
    if (store == null) return result;
    try {
      final String path = await store.write(result.attachment.id, result.bytes);
      if (!_contains(id)) {
        // Removed during the write: the blob is unreachable, drop it.
        await _deleteBlob(path);
        return result;
      }
      return ImageAttachment(
        result.attachment.copyWith(localPath: path),
        result.bytes,
      );
    } on Object {
      // A failed blob write must not block the current send.
      return result;
    }
  }

  bool _contains(String id) =>
      state.any((DraftEntry entry) => entry.draft.id == id);

  /// Adds a file that was rejected before its bytes were read.
  void addRejected({
    required String id,
    required String name,
    required String mime,
    required InputKind kind,
  }) {
    state = <DraftEntry>[
      ...state,
      DraftEntry(
        draft: DraftAttachment(
          id: id,
          name: name,
          mime: mime,
          kind: kind,
          bytes: Uint8List(0),
        ),
        status: DraftStatus.failed,
        error: DraftError.tooLarge,
      ),
    ];
  }

  void remove(String id) {
    DraftEntry? removed;
    final List<DraftEntry> next = <DraftEntry>[];
    for (final DraftEntry entry in state) {
      if (entry.draft.id == id) {
        removed = entry;
      } else {
        next.add(entry);
      }
    }
    if (removed == null) return;
    state = next;
    final String? path = removed.result?.attachment.localPath;
    if (path != null) unawaited(_deleteBlob(path));
  }

  void clear({bool deleteBlobs = true}) {
    if (state.isEmpty) return;
    if (deleteBlobs) {
      for (final DraftEntry entry in state) {
        final String? path = entry.result?.attachment.localPath;
        if (path != null) unawaited(_deleteBlob(path));
      }
    }
    state = const <DraftEntry>[];
  }

  Future<void> _deleteBlob(String path) async {
    try {
      await ref.read(attachmentBlobStoreProvider)?.delete(path);
    } on Object {
      // A stray file is better than losing the draft state update.
    }
  }

  void _replace(
    String id,
    DraftStatus status, {
    NormalizedAttachment? result,
    DraftError? error,
  }) {
    state = <DraftEntry>[
      for (final DraftEntry entry in state)
        if (entry.draft.id == id)
          DraftEntry(
            draft: entry.draft,
            status: status,
            result: result,
            error: error,
          )
        else
          entry,
    ];
  }

  static AiModel _model(List<AiModel> models, String id) {
    for (final AiModel model in models) {
      if (model.id == id) return model;
    }
    return AiModel.fromId(id);
  }

  static String? _firstVisionModel(List<AiModel> models) {
    for (final AiModel model in models) {
      if (model.supportsVision) return model.id;
    }
    return null;
  }

  static DraftError _reason(Object error) {
    if (error is UnsupportedAttachment) return DraftError.unsupported;
    if (error is AttachmentTooLarge) return DraftError.tooLarge;
    if (error is EmptyPdfText) return DraftError.emptyPdf;
    return DraftError.unknown;
  }
}

final NotifierProvider<DraftAttachmentsNotifier, List<DraftEntry>>
draftAttachmentsProvider =
    NotifierProvider<DraftAttachmentsNotifier, List<DraftEntry>>(
      DraftAttachmentsNotifier.new,
    );
