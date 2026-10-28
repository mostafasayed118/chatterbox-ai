import 'package:chat_ai_app/features/notifications/data/platform_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_local_notifications_platform_interface/flutter_local_notifications_platform_interface.dart'
    as flnpi;
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// A platform-interface stand-in so plugin initialisation never reaches a
/// method channel. It is not an Android/iOS implementation, so the plugin's
/// platform resolution returns null and every OS call is a no-op.
class _NoopNotificationsPlatform
    extends flnpi.FlutterLocalNotificationsPlatform {}

void main() {
  flnpi.FlutterLocalNotificationsPlatform? previousPlatform;

  setUpAll(tzdata.initializeTimeZones);

  setUp(() {
    tz.setLocalLocation(tz.getLocation('UTC'));
    try {
      previousPlatform = flnpi.FlutterLocalNotificationsPlatform.instance;
    } on Object {
      previousPlatform = null;
    }
    flnpi.FlutterLocalNotificationsPlatform.instance =
        _NoopNotificationsPlatform();
  });

  tearDown(() {
    tz.setLocalLocation(tz.getLocation('UTC'));
    final flnpi.FlutterLocalNotificationsPlatform? previous = previousPlatform;
    if (previous != null) {
      flnpi.FlutterLocalNotificationsPlatform.instance = previous;
    }
  });

  group('FlutterLocalNotificationsPlatform OS truth', () {
    test('an unavailable permission answer stays unknown', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      expect(
        await FlutterLocalNotificationsPlatform().checkPermission(),
        isNull,
      );
    });

    test('cancel is false while id 1001 remains pending', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      var pending = <PendingNotificationRequest>[];
      final platform = FlutterLocalNotificationsPlatform(
        pendingReader: () async => pending,
        cancelCall: (_) async {},
      );

      expect(await platform.cancel(), isTrue);

      pending = <PendingNotificationRequest>[
        const PendingNotificationRequest(1001, 'title', 'body', null),
      ];
      expect(await platform.cancel(), isFalse);
    });
  });

  group('FlutterLocalNotificationsPlatform timezone setup', () {
    test('init adopts the resolved IANA timezone', () async {
      final platform = FlutterLocalNotificationsPlatform(
        timeZoneResolver: () async => 'Africa/Cairo',
      );

      await platform.init(channelName: 'Chat reminders');

      expect(tz.local.name, 'Africa/Cairo');
    });

    test(
      'a throwing resolver keeps init usable and the location valid',
      () async {
        final platform = FlutterLocalNotificationsPlatform(
          timeZoneResolver: () async => throw StateError('no timezone'),
        );

        await expectLater(
          platform.init(channelName: 'Chat reminders'),
          completes,
        );

        expect(tz.local.name, 'UTC');
      },
    );

    test('an unknown IANA identifier keeps the current location', () async {
      final platform = FlutterLocalNotificationsPlatform(
        timeZoneResolver: () async => 'Not/AZone',
      );

      await expectLater(
        platform.init(channelName: 'Chat reminders'),
        completes,
      );

      expect(tz.local.name, 'UTC');
    });

    test('every schedule re-resolves the local timezone', () async {
      final List<String> zones = <String>['Africa/Cairo', 'America/New_York'];
      var calls = 0;
      final platform = FlutterLocalNotificationsPlatform(
        timeZoneResolver: () async => zones[calls++],
      );

      Future<void> schedule() async {
        try {
          await platform.scheduleDaily(
            hour: 9,
            minute: 0,
            title: 'Chat reminder',
            body: 'Your daily chat reminder is ready.',
          );
        } on Object {
          // The host has no zonedSchedule implementation; the zone is applied
          // before the plugin call, which is what this test observes.
        }
      }

      await schedule();
      expect(tz.local.name, 'Africa/Cairo');

      await schedule();
      expect(tz.local.name, 'America/New_York');
      final tz.TZDateTime next = nextDailyOccurrence(
        location: tz.local,
        now: tz.TZDateTime.now(tz.local),
        hour: 9,
        minute: 0,
      );
      expect(next.location.name, 'America/New_York');
      expect(next.hour, 9);
      expect(next.minute, 0);
      expect(calls, 2);
    });
  });

  group('platform support', () {
    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });

    test('macOS is supported', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;

      expect(FlutterLocalNotificationsPlatform().isSupported, isTrue);
    });

    test('Linux and Windows are not supported', () {
      for (final TargetPlatform target in <TargetPlatform>[
        TargetPlatform.linux,
        TargetPlatform.windows,
      ]) {
        debugDefaultTargetPlatformOverride = target;
        expect(
          FlutterLocalNotificationsPlatform().isSupported,
          isFalse,
          reason: '$target must not claim scheduling support',
        );
      }
    });

    test('web is never supported, even with a mobile platform target', () {
      expect(
        FlutterLocalNotificationsPlatform.supportsPlatform(
          isWeb: true,
          platform: TargetPlatform.android,
        ),
        isFalse,
      );
    });

    test('Android and iOS remain supported', () {
      for (final TargetPlatform target in <TargetPlatform>[
        TargetPlatform.android,
        TargetPlatform.iOS,
      ]) {
        debugDefaultTargetPlatformOverride = target;
        expect(
          FlutterLocalNotificationsPlatform().isSupported,
          isTrue,
          reason: '$target must keep scheduling support',
        );
      }
    });
  });

  group('nextDailyOccurrence', () {
    late tz.Location cairo;

    setUp(() {
      cairo = tz.getLocation('Africa/Cairo');
    });

    test('keeps 08:00 wall time across the April DST start', () {
      final tz.TZDateTime before = nextDailyOccurrence(
        location: cairo,
        now: tz.TZDateTime(cairo, 2024, 4, 24, 9),
        hour: 8,
        minute: 0,
      );
      final tz.TZDateTime after = nextDailyOccurrence(
        location: cairo,
        now: tz.TZDateTime(cairo, 2024, 4, 25, 9),
        hour: 8,
        minute: 0,
      );

      expect(before, tz.TZDateTime(cairo, 2024, 4, 25, 8));
      expect(after, tz.TZDateTime(cairo, 2024, 4, 26, 8));
      expect(before.hour, 8);
      expect(after.hour, 8);
      expect(before.timeZoneOffset, const Duration(hours: 2));
      expect(after.timeZoneOffset, const Duration(hours: 3));
      expect(
        after.difference(before),
        const Duration(hours: 23),
        reason: '24h arithmetic would land at 09:00 on the DST day',
      );
    });

    test('keeps 08:00 wall time across the October DST end', () {
      final tz.TZDateTime before = nextDailyOccurrence(
        location: cairo,
        now: tz.TZDateTime(cairo, 2024, 10, 30, 9),
        hour: 8,
        minute: 0,
      );
      final tz.TZDateTime after = nextDailyOccurrence(
        location: cairo,
        now: tz.TZDateTime(cairo, 2024, 10, 31, 9),
        hour: 8,
        minute: 0,
      );

      expect(before, tz.TZDateTime(cairo, 2024, 10, 31, 8));
      expect(after, tz.TZDateTime(cairo, 2024, 11, 1, 8));
      expect(before.hour, 8);
      expect(after.hour, 8);
      expect(before.timeZoneOffset, const Duration(hours: 3));
      expect(after.timeZoneOffset, const Duration(hours: 2));
      expect(
        after.difference(before),
        const Duration(hours: 25),
        reason: '24h arithmetic would land at 07:00 on the DST day',
      );
    });

    test('a time that is not after now moves to the next calendar day', () {
      final tz.TZDateTime now = tz.TZDateTime(cairo, 2024, 4, 24, 8);

      final tz.TZDateTime next = nextDailyOccurrence(
        location: cairo,
        now: now,
        hour: 8,
        minute: 0,
      );

      expect(next, tz.TZDateTime(cairo, 2024, 4, 25, 8));
    });
  });
}
