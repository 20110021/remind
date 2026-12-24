import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'reminder.dart';

/// Reminders live in one small JSON file. Every call re-reads the file so the
/// UI isolate and the background notification isolate never disagree.
class Store {
  static Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/reminders.json');
  }

  /// Windows can't replace a file that is being read, so calls take turns.
  static Future<void> _last = Future.value();

  static Future<T> _inTurn<T>(Future<T> Function() run) {
    final result = _last.then((_) => run());
    _last = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  static Future<List<Reminder>> load() => _inTurn(_load);

  static Future<void> save(List<Reminder> items) {
    final json = jsonEncode(items.map((e) => e.toJson()).toList());
    return _inTurn(() => _save(json));
  }

  static Future<List<Reminder>> _load() async {
    final f = await _file();
    if (!await f.exists()) return [];
    try {
      final list = jsonDecode(await f.readAsString()) as List;
      return list
          .map((e) => Reminder.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _save(String json) async {
    final f = await _file();
    await f.parent.create(recursive: true);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(json);
    await tmp.rename(f.path);
  }

  static int newId(List<Reminder> items) {
    var max = 0;
    for (final r in items) {
      if (r.id > max) max = r.id;
    }
    return max + 1;
  }
}
