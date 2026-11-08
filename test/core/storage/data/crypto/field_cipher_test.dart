import 'dart:convert';
import 'dart:typed_data';

import 'package:chat_ai_app/core/storage/data/crypto/field_cipher_impl.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _key() => Uint8List.fromList(<int>[for (var i = 0; i < 32; i++) i]);

void main() {
  test('strings round-trip with the same AAD', () {
    final cipher = FieldCipherImpl(_key());
    final sealed = cipher.sealString('مرحبا', aad: 'message.1');
    expect(cipher.openString(sealed, aad: 'message.1'), 'مرحبا');
  });

  test('a different AAD cannot open the string', () {
    final cipher = FieldCipherImpl(_key());
    final sealed = cipher.sealString('secret', aad: 'message.1');
    expect(cipher.openString(sealed, aad: 'message.2'), isNull);
  });

  test('a tampered string envelope returns null', () {
    final cipher = FieldCipherImpl(_key());
    final sealed = cipher.sealString('secret', aad: 'message.1');
    final bytes = base64Decode(sealed.substring(3));
    bytes[bytes.length - 1] ^= 1;
    final tampered = 'v1:${base64Encode(bytes)}';
    expect(cipher.openString(tampered, aad: 'message.1'), isNull);
  });

  test('bytes round-trip at the 1 MB size', () {
    final cipher = FieldCipherImpl(_key());
    final plain = Uint8List.fromList(
      List<int>.generate(1024 * 1024, (int i) => i & 0xff),
    );
    final sealed = cipher.sealBytes(plain, aad: 'file.1');
    expect(cipher.openBytes(sealed, aad: 'file.1'), plain);
  });

  test('empty values round-trip', () {
    final cipher = FieldCipherImpl(_key());
    final sealedString = cipher.sealString('', aad: 'empty');
    expect(cipher.openString(sealedString, aad: 'empty'), '');
    final sealedBytes = cipher.sealBytes(Uint8List(0), aad: 'empty');
    expect(cipher.openBytes(sealedBytes, aad: 'empty'), isEmpty);
  });

  test('a wrong key cannot open either form', () {
    final cipher = FieldCipherImpl(_key());
    final other = FieldCipherImpl(
      Uint8List.fromList(<int>[for (var i = 0; i < 32; i++) 255 - i]),
    );
    final sealedString = cipher.sealString('secret', aad: 'a');
    final sealedBytes = cipher.sealBytes(
      Uint8List.fromList(<int>[1, 2, 3]),
      aad: 'a',
    );
    expect(other.openString(sealedString, aad: 'a'), isNull);
    expect(other.openBytes(sealedBytes, aad: 'a'), isNull);
  });
}
