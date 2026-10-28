/// The recovery-code behavior the presentation layer depends on.
///
/// Declared without Flutter, preferences or key types so widgets can use it
/// without ever touching key material.
abstract interface class RecoveryService {
  /// Whether a recovery envelope is stored.
  bool get isConfigured;

  /// Whether the user declined setup for now.
  bool get isSkipped;

  /// The stored envelope, or null when nothing was saved yet.
  String? get wrapped;

  /// A fresh code in display form. The caller must show it exactly once.
  String generateCode();

  /// Wraps the live data key under [code] and persists the envelope.
  Future<bool> configure(String code);

  /// Records that the user declined setup for now.
  Future<bool> skip();
}
