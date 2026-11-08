import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/streaming_answer.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations_ar.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every gateway error maps to a chat code', () {
    for (final kind in AiErrorKind.values) {
      expect(kind.asChatErrorCode, isA<ChatErrorCode>(), reason: kind.name);
    }
  });

  test('the new gateway errors map to their specific codes', () {
    expect(
      AiErrorKind.outOfCredits.asChatErrorCode,
      ChatErrorCode.outOfCredits,
    );
    expect(AiErrorKind.timeout.asChatErrorCode, ChatErrorCode.timeout);
    expect(
      AiErrorKind.contextLength.asChatErrorCode,
      ChatErrorCode.contextLength,
    );
    expect(
      AiErrorKind.contentFilter.asChatErrorCode,
      ChatErrorCode.contentFilter,
    );
  });

  test('both locales carry the new error copy', () {
    final en = AppLocalizationsEn();
    final ar = AppLocalizationsAr();
    expect(en.errorOutOfCredits, isNotEmpty);
    expect(en.errorTimeout, isNotEmpty);
    expect(en.errorContextLength, isNotEmpty);
    expect(en.errorContentFilter, isNotEmpty);
    expect(ar.errorOutOfCredits, isNotEmpty);
    expect(ar.errorTimeout, isNotEmpty);
    expect(ar.errorContextLength, isNotEmpty);
    expect(ar.errorContentFilter, isNotEmpty);
  });
}
