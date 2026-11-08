import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

/// Opens the app's Drift database in the application documents directory.
QueryExecutor openAppDatabase() => driftDatabase(name: 'chatterbox');
