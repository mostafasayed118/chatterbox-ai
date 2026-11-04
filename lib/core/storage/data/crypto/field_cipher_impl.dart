import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import '../../domain/field_cipher.dart';

/// AES-256-GCM field cipher with a per-field AAD.
final class FieldCipherImpl implements FieldCipher {
  FieldCipherImpl(Uint8List key) : _key = Uint8List.fromList(key) {
    if (_key.length != keyLength) {
      throw ArgumentError.value(
        _key.length,
        'key',
        'AES-256-GCM requires a $keyLength-byte key',
      );
    }
  }

  static const int keyLength = 32;
  static const int nonceLength = 12;
  static const int tagLength = 16;
  static const int _macSizeBits = tagLength * 8;
  static const String _stringPrefix = 'v1:';
  static const List<int> _magic = <int>[0x43, 0x42, 0x46, 0x31]; // CBF1

  static final Random _random = Random.secure();

  final Uint8List _key;

  @override
  String sealString(String plaintext, {required String aad}) {
    final sealed = sealBytes(
      Uint8List.fromList(utf8.encode(plaintext)),
      aad: aad,
    );
    return '$_stringPrefix${base64Encode(sealed)}';
  }

  @override
  String? openString(String envelope, {required String aad}) {
    if (!envelope.startsWith(_stringPrefix)) return null;
    try {
      final sealed = base64Decode(envelope.substring(_stringPrefix.length));
      final plain = openBytes(sealed, aad: aad);
      if (plain == null) return null;
      return utf8.decode(plain);
    } catch (_) {
      return null;
    }
  }

  @override
  Uint8List sealBytes(Uint8List plaintext, {required String aad}) {
    final nonce = _randomBytes(nonceLength);
    final cipher = GCMBlockCipher(AESEngine())..init(
      true,
      AEADParameters(
        KeyParameter(_key),
        _macSizeBits,
        nonce,
        Uint8List.fromList(utf8.encode(aad)),
      ),
    );
    final ciphertext = cipher.process(plaintext);
    return Uint8List.fromList(<int>[..._magic, ...nonce, ...ciphertext]);
  }

  @override
  Uint8List? openBytes(Uint8List envelope, {required String aad}) {
    if (envelope.length < _magic.length + nonceLength + tagLength) return null;
    for (var i = 0; i < _magic.length; i++) {
      if (envelope[i] != _magic[i]) return null;
    }
    try {
      final nonce = Uint8List.sublistView(
        envelope,
        _magic.length,
        _magic.length + nonceLength,
      );
      final ciphertext = Uint8List.sublistView(
        envelope,
        _magic.length + nonceLength,
      );
      final cipher = GCMBlockCipher(AESEngine())..init(
        false,
        AEADParameters(
          KeyParameter(_key),
          _macSizeBits,
          nonce,
          Uint8List.fromList(utf8.encode(aad)),
        ),
      );
      return cipher.process(ciphertext);
    } catch (_) {
      return null;
    }
  }

  Uint8List _randomBytes(int length) {
    final bytes = Uint8List(length);
    for (var i = 0; i < length; i++) {
      bytes[i] = _random.nextInt(256);
    }
    return bytes;
  }
}
