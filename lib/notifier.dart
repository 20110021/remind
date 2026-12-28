import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'actions.dart';
import 'reminder.dart';
import 'store.dart';
import 'turns.dart';

const _actionDone = 'done';
const _actionSnooze = 'snooze';

/// Each reminder owns a block of notification ids:
/// base + 0..[_ahead - 1] for occurrences, base + 63 for a snooze.
const _block = 64;
const _snoozeSlot = 63;

/// Where no repeating schedule fits, the next few occurrences are queued one
/// by one and topped up whenever the app runs.
const _ahead = 24;

/// Finds the isolate of the open app from the one handling notifications.
const _uiPort = 'remind.ui';

int _base(int id) => id * _block;

@pragma('vm:entry-point')
void onBackgroundResponse(NotificationResponse response) async {
  // The open app makes the change itself: two isolates writing the same file
  // could undo each other, and its list would be out of date.
  if (await Notifier.handToApp(response)) return;
  DartPluginRegistrant.ensureInitialized();
  await Notifier.init(background: true);
  await Notifier.handle(response.payload, response.actionId);
}

class Notifier {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static const _system = MethodChannel('remind/system');
  static bool _ready = false;

  /// Whether the platform plugin finished initializing (false on Windows when
  /// registering the app for toasts failed).
  static bool initialized = false;

  /// Without toasts the app still works: it rings by itself while it runs.
  static bool get _usable => !Platform.isWindows || initialized;

  /// Called after the schedule of any reminder changed.
  static void Function()? onScheduleChanged;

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
        appName: '提醒',
        appUserModelId: 'Remind.Remind',
        guid: 'b8a4f0e2-6d1c-4c4b-9a7e-3f2d1c0b5a91',
      ),
    );
    try {
      initialized = await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (r) async {
          await handle(r.payload, r.actionId);
          changes.value++;
        },
        onDidReceiveBackgroundNotificationResponse: onBackgroundResponse,
      ).timeout(const Duration(seconds: 10)) ??
          false;
    } catch (e) {
      if (!Platform.isWindows) rethrow;
      debugPrint('initialize: $e');
    }
    _ready = true;
    if (background) return;
    _listenForActions();

    if (Platform.isWindows && initialized) await _introduceToWindows();

    if (!_usable) return;

    // Channels can't be changed once created; earlier versions used these.
    for (final old in ['reminders', 'alerts']) {
      await _android?.deleteNotificationChannel(channelId: old);
    }

    final launch = await _plugin.getNotificationAppLaunchDetails();
    final r = launch?.notificationResponse;
    if (launch?.didNotificationLaunchApp == true && r != null) {
      await handle(r.payload, r.actionId);
    }
  }

  static void _listenForActions() {
    final port = ReceivePort()
      ..listen((message) async {
        final [reply as SendPort, payload as String?, action as String?] =
            message as List;
        await handle(payload, action);
        changes.value++;
        reply.send(true);
      });
    // A closed app may have left its port behind.
    IsolateNameServer.removePortNameMapping(_uiPort);
    IsolateNameServer.registerPortWithName(port.sendPort, _uiPort);
  }

  /// Returns false if no app is there to answer.
  static Future<bool> handToApp(NotificationResponse r) async {
    final app = IsolateNameServer.lookupPortByName(_uiPort);
    if (app == null) return false;
    final reply = ReceivePort();
    app.send([reply.sendPort, r.payload, r.actionId]);
    try {
      return await reply.first.timeout(const Duration(seconds: 2)) as bool;
    } on TimeoutException {
      return false;
    } finally {
      reply.close();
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

  static Future<void> handle(String? payload, String? action) async {
    final id = int.tryParse(payload ?? '');
    if (id == null) return;
    switch (action) {
      case _actionDone:
        await Actions.completeFired(id);
      case _actionSnooze:
        await Actions.snooze(id);
    }
  }

  static NotificationDetails get _details => NotificationDetails(
        android: const AndroidNotificationDetails(
          'alarms',
          '提醒',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          // Rings at alarm volume, even when notifications are muted.
          audioAttributesUsage: AudioAttributesUsage.alarm,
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
    if (!_usable) return;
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

  /// Schedules are replaced one at a time, so the latest one stays.
  static final _inTurn = Turns();

  @visibleForTesting
  static bool get busy => _inTurn.busy;

  /// Cancel and re-queue everything for one reminder.
  static Future<void> schedule(Reminder r) async {
    await _inTurn(() => _queue(r, DateTime.now()));
    onScheduleChanged?.call();
  }

  /// Takes back what the system would show for [r] up to [until].
  static Future<void> withdraw(Reminder r, DateTime until) =>
      _inTurn(() async {
        await _queue(r, until.add(const Duration(microseconds: 1)));
        final s = r.snoozedUntil;
        if (s != null && !s.isAfter(until)) {
          await _cancel(_base(r.id) + _snoozeSlot);
        }
      });

  static Future<void> showNow(Reminder r) async {
    if (!_usable) return;
    await _plugin.show(
      id: _base(r.id),
      title: r.title,
      body: null,
      notificationDetails: _details,
      payload: '${r.id}',
    );
  }

  static Future<void> _queue(Reminder r, DateTime now) async {
    await _cancelOccurrences(r.id);
    if (r.done) return;
    final base = _base(r.id);

    if (r.repeat == Repeat.none) {
      if (r.at.isAfter(now)) await _at(base, r, r.at);
      return;
    }

    final first = r.nextAfter(now);
    // Months without this day would be left out.
    final skipsMonths = r.repeat == Repeat.monthly && r.at.day > 28;
    if (!Platform.isWindows && !skipsMonths) {
      await _at(base, r, first, match: switch (r.repeat) {
        Repeat.daily => DateTimeComponents.time,
        Repeat.weekly => DateTimeComponents.dayOfWeekAndTime,
        Repeat.monthly => DateTimeComponents.dayOfMonthAndTime,
        Repeat.none => null,
      });
      // The plugin starts at the next match, even if that is before [first].
      try {
        await _system.invokeMethod<void>('startRepeatAt', {
          'id': base,
          'at': first.millisecondsSinceEpoch,
        });
      } catch (e) {
        debugPrint('startRepeatAt: $e');
      }
      return;
    }

    var t = first;
    for (var k = 0; k < _ahead; k++) {
      await _at(base + k, r, t);
      t = r.nextAfter(t.add(const Duration(minutes: 1)));
    }
  }

  static Future<void> snooze(Reminder r, DateTime until) async {
    await _cancel(_base(r.id) + _snoozeSlot);
    await _at(_base(r.id) + _snoozeSlot, r, until);
    onScheduleChanged?.call();
  }

  static Future<void> cancelSnooze(int id) => _cancel(_base(id) + _snoozeSlot);

  static Future<void> _cancel(int nid) async {
    if (_usable) await _plugin.cancel(id: nid);
  }

  static Future<void> cancel(int id) => _inTurn(() async {
        await _cancelOccurrences(id);
        await cancelSnooze(id);
      });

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
    if (Platform.isWindows) {
      for (var k = 0; k < _ahead; k++) {
        await _cancel(base + k);
      }
      return;
    }
    // Usually there is only one, and each call takes a moment.
    final held = {...await pendingIds(), ...await deliveredIds()};
    await _cancel(base);
    for (var k = 1; k < _ahead; k++) {
      if (held.contains(base + k)) await _cancel(base + k);
    }
  }

  /// Re-queue all reminders, e.g. on launch, so Windows stays topped up and
  /// Android picks up any change in time zone.
  static Future<void> rescheduleAll() async {
    for (final Reminder(:id) in await Store.load()) {
      // Read again each time: it may have been changed in the meantime.
      for (final r in await Store.load()) {
        if (r.id == id) await schedule(r);
      }
    }
  }
}
