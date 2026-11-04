import 'package:drift/drift.dart';

/// Web keeps the pre-rewrite SharedPreferences store, so this path is never
/// called. It exists to keep `flutter build web` compiling.
QueryExecutor openAppDatabase() =>
    throw UnsupportedError(
      'The Drift storage is native-only; web uses PrefsConversationStore.',
    );
