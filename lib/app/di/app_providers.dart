import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The cipher active for this launch, or null for a session-only launch or a
/// test boot with encryption disabled.
///
/// Boot overrides this with the cipher it created. Widgets must never read the
/// key bytes through it; recovery setup goes through
/// `recoveryCodeServiceProvider`, which owns key access.
final conversationCipherProvider = Provider<ConversationCipher?>((ref) => null);
