import 'dart:io';
import 'dart:typed_data';

import 'package:chat_ai_app/core/storage/domain/field_cipher.dart';
import 'package:path_provider/path_provider.dart';

import '../../domain/ports/attachment_blob_store.dart';

/// Writes encrypted originals to an app-private directory.
final class EncryptedAttachmentBlobStore implements AttachmentBlobStore {
  EncryptedAttachmentBlobStore({
    required FieldCipher cipher,
    Future<Directory> Function()? directory,
  }) : _cipher = cipher,
       _directory = directory ?? _defaultDirectory;

  static const String _suffix = '.bin';

  final FieldCipher _cipher;
  final Future<Directory> Function() _directory;

  static Future<Directory> _defaultDirectory() async {
    final Directory base = await getApplicationSupportDirectory();
    return Directory('${base.path}${Platform.pathSeparator}attachments');
  }

  /// AAD bound to one attachment id, matching the sealed blob.
  static String aadFor(String id) => 'chatterbox.attachment.bytes.v1:$id';

  @override
  Future<String> write(String id, Uint8List bytes) async {
    final Directory directory = await _directory();
    await directory.create(recursive: true);
    final File file = File(
      '${directory.path}${Platform.pathSeparator}$id$_suffix',
    );
    final Uint8List sealed = _cipher.sealBytes(bytes, aad: aadFor(id));
    final File temporary = File('${file.path}.tmp');
    await temporary.writeAsBytes(sealed, flush: true);
    // Windows rename does not replace an existing destination.
    if (await file.exists()) await file.delete();
    await temporary.rename(file.path);
    return file.path;
  }

  @override
  Future<Uint8List?> read(String path) async {
    final File file = File(path);
    if (!await file.exists()) return null;
    final Uint8List sealed = await file.readAsBytes();
    return _cipher.openBytes(sealed, aad: aadFor(_idFromPath(path)));
  }

  @override
  Future<void> delete(String path) async {
    final File file = File(path);
    if (await file.exists()) await file.delete();
  }

  static String _idFromPath(String path) {
    final String name = path.split(RegExp(r'[/\\]')).last;
    return name.endsWith(_suffix)
        ? name.substring(0, name.length - _suffix.length)
        : name;
  }
}

/// Native factory; the stub returns null on platforms without a file store.
AttachmentBlobStore? createAttachmentBlobStore(FieldCipher cipher) =>
    EncryptedAttachmentBlobStore(cipher: cipher);
