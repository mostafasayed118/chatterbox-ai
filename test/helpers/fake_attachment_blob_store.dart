import 'dart:typed_data';

import 'package:chat_ai_app/features/chat/domain/ports/attachment_blob_store.dart';

/// In-memory blob store used by tests; records deletes.
final class FakeAttachmentBlobStore implements AttachmentBlobStore {
  final Map<String, Uint8List> files = <String, Uint8List>{};
  final List<String> deleted = <String>[];
  String? readPath;

  @override
  Future<String> write(String id, Uint8List bytes) async {
    final path = '/private/$id.bin';
    files[path] = bytes;
    return path;
  }

  @override
  Future<Uint8List?> read(String path) async {
    readPath = path;
    return files[path];
  }

  @override
  Future<void> delete(String path) async {
    deleted.add(path);
    files.remove(path);
  }
}
