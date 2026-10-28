import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/chat/domain/services/conversation_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One service per provider scope: the coalesced write and the monotonic clock
/// must survive a notifier rebuild.
final conversationServiceProvider = Provider<ConversationService>(
  (ref) => ConversationService(ref.watch(conversationStoreProvider)),
);
