import 'dart:typed_data';

/// Authenticated encryption for one database/file field.
abstract interface class FieldCipher {
  /// Seals [plaintext] with [aad] bound to the field.
  String sealString(String plaintext, {required String aad});

  /// Opens a string sealed by [sealString]; null when the AAD, key or bytes
  /// do not authenticate.
  String? openString(String envelope, {required String aad});

  /// Seals raw bytes with [aad] bound to the file/field.
  Uint8List sealBytes(Uint8List plaintext, {required String aad});

  /// Opens bytes sealed by [sealBytes]; null on any authentication failure.
  Uint8List? openBytes(Uint8List envelope, {required String aad});
}
