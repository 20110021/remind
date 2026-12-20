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

  static Future<List<Reminder>> load() async {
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

  static Future<void> save(List<Reminder> items) async {
    final f = await _file();
    await f.parent.create(recursive: true);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(items.map((e) => e.toJson()).toList()));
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
