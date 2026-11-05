import 'package:chat_ai_app/app/di/attachment_overrides.dart';
import 'package:chat_ai_app/app/di/app_providers.dart';
import 'package:chat_ai_app/app/di/core_flags.dart';
import 'package:chat_ai_app/core/ai/data/river/retry_policy.dart';
import 'package:chat_ai_app/core/ai/data/river/river_ai_service.dart';
import 'package:chat_ai_app/core/ai/data/river/river_engine.dart';
import 'package:chat_ai_app/core/ai/domain/advanced_settings.dart';
import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/advanced_settings_provider.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/storage/data/crypto/field_cipher_impl.dart';
import 'package:chat_ai_app/features/chat/data/audio/openai_audio_transcription_adapter.dart';
import 'package:chat_ai_app/features/chat/data/documents/pdfrx_document_adapter.dart';
import 'package:chat_ai_app/features/chat/data/files/attachment_blob_store.dart';
import 'package:chat_ai_app/features/chat/data/images/image_transform_adapter.dart';
import 'package:chat_ai_app/features/chat/data/ocr/ocr.dart';
import 'package:chat_ai_app/features/chat/data/video/video_frame.dart';
import 'package:chat_ai_app/features/chat/data/voice/speech_to_text_adapter.dart';
import 'package:chat_ai_app/features/chat/domain/services/attachment_normalizer.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/draft_attachment_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/voice_input_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:chat_ai_app/core/presentation/clipboard/clipboard_service.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/notifications/data/platform_notifications.dart';
import 'package:chat_ai_app/features/notifications/data/prefs_reminder_store.dart';
import 'package:chat_ai_app/features/notifications/presentation/providers/notification_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Stateless ports whose adapter every launch builds the same way.
///
/// The AI factory lives here because `core/ai/data` may only be imported by
/// `app/`; the rest of the app resolves the service through
/// `aiServiceProvider`. The notification adapters and the system clipboard live
/// here for the same reason: the port interfaces live in `domain/ports`; the
/// providers live in presentation, and `app/` composes their data
/// implementations.
List<Override> appOverrides({CoreFlags? flags}) {
  final resolved = flags ?? CoreFlags.fromEnvironment();
  return <Override>[
    aiServiceFactoryProvider.overrideWithValue(
      (ApiConfig config) => RiverAiService(config: config),
    ),
    if (resolved.useNewAiCore)
      aiGatewayProvider.overrideWith((ref) {
        final AdvancedSettings settings =
            ref.watch(advancedSettingsProvider).value ??
            AdvancedSettings.defaults;
        final engine = RiverEngine(
          config: ref.watch(apiConfigProvider),
          retryPolicy: RetryPolicy(
            maxAttempts: settings.retryAttempts,
            baseDelay: const Duration(seconds: 1),
            maxDelay: const Duration(seconds: 30),
          ),
          requestTimeout: Duration(seconds: settings.requestTimeoutSeconds),
        );
        ref.onDispose(engine.dispose);
        return engine;
      }),
    if (resolved.useNewAiCore)
      attachmentNormalizerProvider.overrideWith((ref) {
        final AdvancedSettings settings =
            ref.watch(advancedSettingsProvider).value ??
            AdvancedSettings.defaults;
        return AttachmentNormalizer(
          documents: const PdfrxDocumentAdapter(),
          images: const ImageTransformAdapter(),
          renderer: const PdfrxDocumentAdapter(),
          describer: GatewayVisionDescriber(ref.watch(aiGatewayProvider)),
          transcriptions: OpenAiAudioTranscriptionAdapter(
            config: ref.watch(apiConfigProvider),
            model: settings.transcriptionModel,
            language: settings.transcriptionLanguage,
          ),
          videos: kIsWeb ? null : createVideoFramePort(),
          ocr: kIsWeb ? null : createOcrPort(),
        );
      }),
    if (resolved.useNewAiCore)
      attachmentBlobStoreProvider.overrideWith((ref) {
        final cipher = ref.watch(conversationCipherProvider);
        if (cipher == null) return null;
        return createAttachmentBlobStore(FieldCipherImpl(cipher.key));
      }),
    if (resolved.useNewAiCore && !kIsWeb)
      speechToTextProvider.overrideWith((ref) => SpeechToTextAdapter()),
    clipboardServiceProvider.overrideWithValue(const SystemClipboardService()),
    notificationPlatformProvider.overrideWithValue(
      FlutterLocalNotificationsPlatform(),
    ),
    reminderStoreProvider.overrideWith(
      (ref) => PrefsReminderStore(ref.watch(sharedPreferencesProvider)),
    ),
  ];
}
