import 'dart:io';
import 'dart:typed_data';

import 'package:chat_ai_app/core/storage/data/crypto/field_cipher_impl.dart';
import 'package:chat_ai_app/features/chat/data/files/attachment_blob_store_io.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _key([int seed = 0]) =>
    Uint8List.fromList(<int>[for (var i = 0; i < 32; i++) (i + seed) % 256]);

void main() {
  test('the original round-trips and is not stored in plaintext', () async {
    final Directory dir = await Directory.systemTemp.createTemp('blob_test');
    addTearDown(() => dir.delete(recursive: true));
    final store = EncryptedAttachmentBlobStore(
      cipher: FieldCipherImpl(_key()),
      directory: () async => dir,
    );
    final Uint8List plaintext = Uint8List.fromList(<int>[1, 2, 3, 4, 5]);

    final String path = await store.write('a1', plaintext);
    final Uint8List onDisk = await File(path).readAsBytes();

    expect(onDisk, isNot(plaintext));
    expect(await store.read(path), plaintext);
  });

  test('another key cannot open the blob', () async {
    final Directory dir = await Directory.systemTemp.createTemp('blob_key');
    addTearDown(() => dir.delete(recursive: true));
    final store = EncryptedAttachmentBlobStore(
      cipher: FieldCipherImpl(_key()),
      directory: () async => dir,
    );
    final String path = await store.write(
      'a1',
      Uint8List.fromList(<int>[9, 9]),
    );

    final wrong = EncryptedAttachmentBlobStore(
      cipher: FieldCipherImpl(_key(1)),
      directory: () async => dir,
    );
    expect(await wrong.read(path), isNull);
  });

  test('delete removes the file and a missing path reads null', () async {
    final Directory dir = await Directory.systemTemp.createTemp('blob_del');
    addTearDown(() => dir.delete(recursive: true));
    final store = EncryptedAttachmentBlobStore(
      cipher: FieldCipherImpl(_key()),
      directory: () async => dir,
    );
    final String path = await store.write('a1', Uint8List.fromList(<int>[1]));

    await store.delete(path);

    expect(await File(path).exists(), isFalse);
    expect(await store.read(path), isNull);
  });
}
