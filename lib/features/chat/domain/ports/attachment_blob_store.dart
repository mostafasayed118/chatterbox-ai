import 'dart:typed_data';

/// Stores the encrypted original of an attachment outside the database.
abstract interface class AttachmentBlobStore {
  /// Writes [bytes] under [id] and returns the opaque path to persist.
  Future<String> write(String id, Uint8List bytes);

  /// Reads and decrypts the blob at [path]; null when it is missing or fails
  /// authentication.
  Future<Uint8List?> read(String path);

  Future<void> delete(String path);
}
