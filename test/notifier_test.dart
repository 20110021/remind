import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:remind/notifier.dart';
import 'package:remind/reminder.dart';
import 'package:remind/store.dart';

import 'fakes.dart';

void main() {
  setUp(setUpFakes);

  test('a repeat starts on its first day, not at the next match', () async {
    final now = DateTime.now();
    final at = DateTime(now.year, now.month, now.day + 9, 9);
    await Notifier.schedule(
        Reminder(id: 2, title: 'a', at: at, repeat: Repeat.daily));

    expect(callsTo('zonedSchedule'), hasLength(1));
    expect(callsTo('startRepeatAt').single.arguments,
        {'id': 128, 'at': at.millisecondsSinceEpoch});
  });

  test('a monthly repeat on the 31st is queued for shorter months too',
      () async {
    final r = Reminder(
        id: 1, title: 'a', at: DateTime(2026, 1, 31, 9), repeat: Repeat.monthly);
    await Notifier.schedule(r);

    final dates = [
      for (final MethodCall(:arguments) in callsTo('zonedSchedule'))
        DateTime.parse((arguments as Map)['scheduledDateTime'] as String),
    ];
    expect(dates, hasLength(24));
    for (var i = 1; i < dates.length; i++) {
      final months = (dates[i].year - dates[i - 1].year) * 12 +
          dates[i].month -
          dates[i - 1].month;
      expect(months, 1);
    }
    expect(callsTo('startRepeatAt'), isEmpty);
  });

  test('a notification answered while the app is open goes through the app',
      () async {
    await Notifier.init();
    await Store.update((items) => items.add(
        Reminder(id: 1, title: 'a', at: DateTime(2026, 1, 1, 9))));
    final before = Notifier.changes.value;

    final handled = await Notifier.handToApp(const NotificationResponse(
      notificationResponseType:
          NotificationResponseType.selectedNotificationAction,
      actionId: 'done',
      payload: '1',
    ));
    expect(handled, isTrue);
    expect((await Store.load()).single.done, isTrue);
    expect(Notifier.changes.value, before + 1);
  });
}
