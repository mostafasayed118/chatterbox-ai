import 'package:chat_ai_app/features/notifications/domain/ports/reminder_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reminder preference keys never change', () {
    expect(ReminderStore.enabledKey, 'notifications.reminder_enabled');
    expect(ReminderStore.timeKey, 'notifications.reminder_time');
    expect(ReminderStore.hourKey, 'notifications.reminder_hour');
    expect(ReminderStore.minuteKey, 'notifications.reminder_minute');
    expect(ReminderStore.languageKey, 'notifications.reminder_language');
    expect(ReminderStore.copyKey, 'notifications.reminder_copy');
    expect(ReminderStore.cleanupKey, 'notifications.reminder_cleanup_pending');
  });
}
