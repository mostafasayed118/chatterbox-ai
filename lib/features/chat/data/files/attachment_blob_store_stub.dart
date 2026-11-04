import 'package:chat_ai_app/core/storage/domain/field_cipher.dart';

import '../../domain/ports/attachment_blob_store.dart';

/// Web has no app-private file store; attachments stay in-memory for the
/// request that carries them.
AttachmentBlobStore? createAttachmentBlobStore(FieldCipher cipher) => null;
