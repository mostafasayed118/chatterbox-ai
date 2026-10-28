import 'package:chat_ai_app/features/notifications/data/prefs_reminder_store.dart';
import 'package:chat_ai_app/features/notifications/domain/entities/reminder_settings.dart';
import 'package:chat_ai_app/features/notifications/domain/ports/reminder_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<PrefsReminderStore> buildStore(
    Map<String, Object> initialValues,
  ) async {
    SharedPreferences.setMockInitialValues(initialValues);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return PrefsReminderStore(prefs);
  }

  group('PrefsReminderStore time persistence', () {
    test('setTime writes one atomic value, not separate keys', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final PrefsReminderStore store = PrefsReminderStore(prefs);

      expect(await store.setTime(18, 30), isTrue);

      expect(prefs.getString(ReminderStore.timeKey), '18:30');
      expect(prefs.getInt(ReminderStore.hourKey), isNull);
      expect(prefs.getInt(ReminderStore.minuteKey), isNull);
      final ReminderSnapshot snapshot = store.read();
      expect(snapshot.hour, 18);
      expect(snapshot.minute, 30);
    });

    test(
      'reads legacy hour and minute keys when no atomic value exists',
      () async {
        final PrefsReminderStore store = await buildStore(<String, Object>{
          ReminderStore.hourKey: 8,
          ReminderStore.minuteKey: 30,
        });

        final ReminderSnapshot snapshot = store.read();

        expect(snapshot.hour, 8);
        expect(snapshot.minute, 30);
      },
    );

    test('the atomic value wins over stale legacy keys', () async {
      final PrefsReminderStore store = await buildStore(<String, Object>{
        ReminderStore.timeKey: '18:30',
        ReminderStore.hourKey: 8,
        ReminderStore.minuteKey: 30,
      });

      final ReminderSnapshot snapshot = store.read();

      expect(snapshot.hour, 18);
      expect(snapshot.minute, 30);
    });

    test('a malformed atomic value falls back to legacy keys', () async {
      final PrefsReminderStore store = await buildStore(<String, Object>{
        ReminderStore.timeKey: 'not-a-time',
        ReminderStore.hourKey: 8,
        ReminderStore.minuteKey: 30,
      });

      final ReminderSnapshot snapshot = store.read();

      expect(snapshot.hour, 8);
      expect(snapshot.minute, 30);
    });

    test('an out-of-range atomic value falls back to legacy keys', () async {
      final PrefsReminderStore store = await buildStore(<String, Object>{
        ReminderStore.timeKey: '25:61',
        ReminderStore.hourKey: 8,
        ReminderStore.minuteKey: 30,
      });

      final ReminderSnapshot snapshot = store.read();

      expect(snapshot.hour, 8);
      expect(snapshot.minute, 30);
    });

    test('an incomplete legacy pair is not surfaced as half a time', () async {
      final PrefsReminderStore store = await buildStore(<String, Object>{
        ReminderStore.hourKey: 8,
      });

      final ReminderSnapshot snapshot = store.read();

      expect(snapshot.hour, isNull);
      expect(snapshot.minute, isNull);
    });
  });

  group('durable write reporting', () {
    test('setEnabled reports a refused write', () async {
      final _ScriptedPreferences prefs = _ScriptedPreferences()..refuse = true;
      final PrefsReminderStore store = PrefsReminderStore(prefs);

      expect(await store.setEnabled(true), isFalse);
      expect(prefs.values[ReminderStore.enabledKey], isNull);
    });

    test('setTime reports a refused write', () async {
      final _ScriptedPreferences prefs = _ScriptedPreferences()..refuse = true;
      final PrefsReminderStore store = PrefsReminderStore(prefs);

      expect(await store.setTime(18, 30), isFalse);
      expect(prefs.values[ReminderStore.timeKey], isNull);
    });

    test('setLanguage reports a refused write', () async {
      final _ScriptedPreferences prefs = _ScriptedPreferences()..refuse = true;
      final PrefsReminderStore store = PrefsReminderStore(prefs);

      expect(await store.setLanguage('ar'), isFalse);
      expect(prefs.values[ReminderStore.languageKey], isNull);
    });

    test('setCopyFingerprint reports a refused write', () async {
      final _ScriptedPreferences prefs = _ScriptedPreferences()..refuse = true;
      final PrefsReminderStore store = PrefsReminderStore(prefs);

      expect(await store.setCopyFingerprint('title'), isFalse);
      expect(prefs.values[ReminderStore.copyKey], isNull);
    });

    test('setCleanupPending reports a refused write', () async {
      final _ScriptedPreferences prefs = _ScriptedPreferences()..refuse = true;
      final PrefsReminderStore store = PrefsReminderStore(prefs);

      expect(await store.setCleanupPending(true), isFalse);
      expect(prefs.values[ReminderStore.cleanupKey], isNull);
    });

    test('a throwing platform write is reported as failure', () async {
      final _ScriptedPreferences prefs =
          _ScriptedPreferences()..throwOnWrite = true;
      final PrefsReminderStore store = PrefsReminderStore(prefs);

      expect(await store.setEnabled(true), isFalse);
      expect(await store.setTime(8, 0), isFalse);
      expect(await store.setLanguage('en'), isFalse);
      expect(await store.setCopyFingerprint('copy'), isFalse);
    });

    test('successful writes are reported as success', () async {
      final _ScriptedPreferences prefs = _ScriptedPreferences();
      final PrefsReminderStore store = PrefsReminderStore(prefs);

      expect(await store.setEnabled(true), isTrue);
      expect(await store.setTime(8, 0), isTrue);
      expect(await store.setLanguage('en'), isTrue);
      expect(await store.setCopyFingerprint('copy'), isTrue);
      expect(store.read().enabled, isTrue);
      expect(store.read().hour, 8);
      expect(store.read().minute, 0);
      expect(store.read().languageCode, 'en');
      expect(store.read().copyFingerprint, 'copy');
    });
  });

  group('cleanup marker', () {
    test('defaults to false and round-trips through preferences', () async {
      final PrefsReminderStore store = await buildStore(<String, Object>{});

      expect(store.read().cleanupPending, isFalse);
      expect(await store.setCleanupPending(true), isTrue);
      expect(store.read().cleanupPending, isTrue);
      expect(await store.setCleanupPending(false), isTrue);
      expect(store.read().cleanupPending, isFalse);
    });

    test('is restored from a stored value', () async {
      final PrefsReminderStore store = await buildStore(<String, Object>{
        ReminderStore.cleanupKey: true,
      });

      expect(store.read().cleanupPending, isTrue);
    });
  });
}

/// A [SharedPreferences] double whose writes can be refused or throw.
class _ScriptedPreferences implements SharedPreferences {
  final Map<String, Object> values = <String, Object>{};
  bool refuse = false;
  bool throwOnWrite = false;

  void _maybeThrow() {
    if (throwOnWrite) throw StateError('preferences refused');
  }

  @override
  bool? getBool(String key) => values[key] as bool?;

  @override
  int? getInt(String key) => values[key] as int?;

  @override
  String? getString(String key) => values[key] as String?;

  @override
  Set<String> getKeys() => Set<String>.from(values.keys);

  @override
  bool containsKey(String key) => values.containsKey(key);

  @override
  Future<bool> setBool(String key, bool value) async {
    _maybeThrow();
    if (refuse) return false;
    values[key] = value;
    return true;
  }

  @override
  Future<bool> setString(String key, String value) async {
    _maybeThrow();
    if (refuse) return false;
    values[key] = value;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
