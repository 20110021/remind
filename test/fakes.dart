import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

late Directory dir;

/// Calls the app made to the notification plugin and to the system.
final calls = <MethodCall>[];

File get stored => File('${dir.path}/reminders.json');

List<dynamic> readStored() => jsonDecode(stored.readAsStringSync()) as List;

Iterable<MethodCall> callsTo(String method) =>
    calls.where((c) => c.method == method);

/// Gives the test its own folder and a silent notification system.
void setUpFakes() {
  tzdata.initializeTimeZones();
  dir = Directory.systemTemp.createTempSync('remind');
  calls.clear();
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  for (final (name, answers) in [
    (
      'plugins.flutter.io/path_provider',
      {'getApplicationSupportDirectory': dir.path}
    ),
    (
      'dexterous.com/flutter/local_notifications',
      {
        'initialize': true,
        'canScheduleExactNotifications': true,
        'pendingNotificationRequests': <Object>[],
        'getActiveNotifications': <Object>[],
      }
    ),
    ('remind/system', <String, Object>{}),
  ]) {
    messenger.setMockMethodCallHandler(MethodChannel(name), (call) async {
      calls.add(call);
      return answers[call.method];
    });
  }
  addTearDown(() => dir.deleteSync(recursive: true));
}
