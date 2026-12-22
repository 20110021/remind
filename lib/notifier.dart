import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'actions.dart';
import 'reminder.dart';

const _actionDone = 'done';
const _actionSnooze = 'snooze';

/// Each reminder owns a block of notification ids:
/// base + 0..[_windowsAhead - 1] for occurrences, base + 63 for a snooze.
const _block = 64;
const _snoozeSlot = 63;

/// Windows has no repeating schedule, so the next few occurrences are queued
/// one by one and topped up whenever the app runs.
const _windowsAhead = 24;

int _base(int id) => id * _block;

@pragma('vm:entry-point')
void onBackgroundResponse(NotificationResponse response) async {
  DartPluginRegistrant.ensureInitialized();
  await Notifier.init(background: true);
  await Notifier.handle(response);
}

class Notifier {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static const _system = MethodChannel('remind/system');
  static bool _ready = false;

  /// Whether the platform plugin finished initializing (false on Windows when
  /// registering the app for toasts failed).
  static bool initialized = false;

  /// Bumped when a notification action changed stored data while the UI runs.
  static final changes = ValueNotifier<int>(0);

  static Future<void> init({bool background = false}) async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    try {
      final name = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(name.identifier));
    } catch (_) {
      // Fall back to UTC offsets computed from DateTime below.
    }

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@drawable/ic_notification'),
      windows: WindowsInitializationSettings(
        appName: 'Remind',
        appUserModelId: 'Remind.Remind',
        guid: 'b8a4f0e2-6d1c-4c4b-9a7e-3f2d1c0b5a91',
      ),
    );
    initialized = await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (r) async {
        await handle(r);
        changes.value++;
      },
      onDidReceiveBackgroundNotificationResponse: onBackgroundResponse,
    ) ??
        false;
    _ready = true;
    if (background) return;

    if (Platform.isWindows && initialized) await _introduceToWindows();

    // v0.1.0 used a default-importance channel that some systems keep silent.
    await _android?.deleteNotificationChannel(channelId: 'reminders');

    final launch = await _plugin.getNotificationAppLaunchDetails();
    final r = launch?.notificationResponse;
    if (launch?.didNotificationLaunchApp == true && r != null) {
      await handle(r);
    }
  }

  static AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  static Future<void> requestPermissions() async {
    final android = _android;
    if (android == null) return;
    await android.requestNotificationsPermission();
    final exact = await android.canScheduleExactNotifications() ?? true;
    if (!exact) await android.requestExactAlarmsPermission();
    // Asked once; some phones drop the alarms of battery-optimized apps.
    await _system.invokeMethod<void>('requestBatteryExemption');
  }

  /// Windows drops scheduled toasts until the app has shown one, so show one
  /// without a popup the first time and remove it again.
  static Future<void> _introduceToWindows() async {
    try {
      final shown = await _system.invokeMethod<bool>('showIntroToast');
      if (shown != true) return;
      // Showing is asynchronous, so it can't be removed right away.
      unawaited(Future<void>.delayed(const Duration(seconds: 2), () {
        return _system.invokeMethod<void>('clearIntroToast');
      }).catchError((Object e) => debugPrint('clearIntroToast: $e')));
    } on PlatformException catch (e) {
      debugPrint('showIntroToast: $e');
    }
  }

  static Future<void> handle(NotificationResponse r) async {
    final payload = int.tryParse(r.payload ?? '');
    if (payload == null) return;
    switch (r.actionId) {
      case _actionDone:
        await Actions.completeFired(payload);
      case _actionSnooze:
        await Actions.snooze(payload);
    }
  }

  static NotificationDetails get _details => NotificationDetails(
        android: const AndroidNotificationDetails(
          'alerts',
          '提醒',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.reminder,
          visibility: NotificationVisibility.public,
          ticker: '提醒',
          actions: [
            AndroidNotificationAction(_actionDone, '完成'),
            AndroidNotificationAction(_actionSnooze, '10 分钟后'),
          ],
        ),
        windows: WindowsNotificationDetails(
          duration: WindowsNotificationDuration.long,
          actions: const [
            WindowsAction(content: '完成', arguments: _actionDone),
            WindowsAction(content: '10 分钟后', arguments: _actionSnooze),
          ],
        ),
      );

  static tz.TZDateTime _tz(DateTime t) => tz.TZDateTime.from(t, tz.local);

  /// Alarm-clock alarms are exempt from Doze and from most vendor battery
  /// savers, which otherwise drop ordinary exact alarms of background apps.
  static Future<AndroidScheduleMode> _androidMode() async {
    final exact = await _android?.canScheduleExactNotifications() ?? true;
    return exact
        ? AndroidScheduleMode.alarmClock
        : AndroidScheduleMode.inexactAllowWhileIdle;
  }

  static Future<void> _at(int nid, Reminder r, DateTime when,
      {DateTimeComponents? match}) async {
    await _plugin.zonedSchedule(
      id: nid,
      title: r.title,
      body: null,
      scheduledDate: _tz(when),
      notificationDetails: _details,
      androidScheduleMode: await _androidMode(),
      matchDateTimeComponents: match,
      payload: '${r.id}',
    );
  }

  /// Cancel and re-queue everything for one reminder.
  static Future<void> schedule(Reminder r) async {
    await _cancelOccurrences(r.id);
    if (r.done) return;
    final now = DateTime.now();
    final base = _base(r.id);

    if (r.repeat == Repeat.none) {
      if (r.at.isAfter(now)) await _at(base, r, r.at);
      return;
    }

    final first = r.nextAfter(now);
    if (!Platform.isWindows) {
      await _at(base, r, first, match: switch (r.repeat) {
        Repeat.daily => DateTimeComponents.time,
        Repeat.weekly => DateTimeComponents.dayOfWeekAndTime,
        Repeat.monthly => DateTimeComponents.dayOfMonthAndTime,
        Repeat.none => null,
      });
      return;
    }

    var t = first;
    for (var k = 0; k < _windowsAhead; k++) {
      await _at(base + k, r, t);
      t = r.nextAfter(t.add(const Duration(minutes: 1)));
    }
  }

  static Future<void> snooze(Reminder r, Duration d) async {
    await _plugin.cancel(id: _base(r.id) + _snoozeSlot);
    await _at(_base(r.id) + _snoozeSlot, r, DateTime.now().add(d));
  }

  static Future<void> cancelSnooze(int id) =>
      _plugin.cancel(id: _base(id) + _snoozeSlot);

  static Future<void> cancel(int id) async {
    await _cancelOccurrences(id);
    await cancelSnooze(id);
  }

  /// Ids of notifications the system currently holds for the future.
  static Future<List<int>> pendingIds() async =>
      (await _plugin.pendingNotificationRequests()).map((e) => e.id).toList();

  /// Ids of notifications the system has delivered and still shows.
  static Future<List<int>> deliveredIds() async =>
      (await _plugin.getActiveNotifications())
          .map((e) => e.id)
          .nonNulls
          .toList();

  static Future<void> _cancelOccurrences(int id) async {
    final base = _base(id);
    final n = Platform.isWindows ? _windowsAhead : 1;
    for (var k = 0; k < n; k++) {
      await _plugin.cancel(id: base + k);
    }
  }

  /// Re-queue all reminders, e.g. on launch, so Windows stays topped up and
  /// Android picks up any change in time zone.
  static Future<void> rescheduleAll(List<Reminder> items) async {
    for (final r in items) {
      await schedule(r);
    }
  }
}
