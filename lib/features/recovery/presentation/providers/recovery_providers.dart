import 'package:chat_ai_app/features/recovery/domain/ports/recovery_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The app-wide recovery service, scoped to the boot cipher.
///
/// Boot owns the cipher and preferences, so it must override this in
/// `BootstrapResult.overrides`; there is no safe default outside a real launch.
final recoveryCodeServiceProvider = Provider<RecoveryService>(
  (ref) =>
      throw UnimplementedError(
        'recoveryCodeServiceProvider must be overridden in ProviderScope',
      ),
);
