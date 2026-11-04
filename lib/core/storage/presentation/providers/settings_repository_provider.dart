import 'package:chat_ai_app/core/storage/domain/settings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The typed settings port. Boot installs the Drift adapter (or the prefs
/// fallback on web/flag-off); tests override it directly.
final Provider<SettingsRepository> settingsRepositoryProvider =
    Provider<SettingsRepository>(
      (ref) =>
          throw UnimplementedError(
            'settingsRepositoryProvider must be overridden in ProviderScope',
          ),
    );
