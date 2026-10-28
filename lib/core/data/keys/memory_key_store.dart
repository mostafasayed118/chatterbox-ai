import 'package:chat_ai_app/core/domain/ports/key_store.dart';

/// In-memory store, used by tests.
class MemoryKeyStore extends KeyStore {
  MemoryKeyStore([this._value]);

  String? _value;

  String? get value => _value;

  @override
  Future<String?> read() async => _value;

  @override
  Future<bool> write(String value) async {
    _value = value;
    return true;
  }

  @override
  Future<bool> delete() async {
    _value = null;
    return true;
  }
}
