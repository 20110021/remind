import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'reminder.dart';
import 'turns.dart';

/// Reminders live in one small JSON file, next to its previous version in case
/// it gets damaged. Every call re-reads the file so the UI isolate and the
/// background notification isolate never disagree.
class Store {
  static Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/reminders.json');
  }

  /// Windows can't replace a file that is being read, so calls take turns.
  static final _inTurn = Turns();

  @visibleForTesting
  static bool get busy => _inTurn.busy;

  static Future<List<Reminder>> load() => _inTurn(_load);

  /// Applies [change] to what is stored right now, so that nothing written in
  /// the meantime gets lost, and returns the result.
  static Future<List<Reminder>> update(
          void Function(List<Reminder> items) change) =>
      _inTurn(() async {
        final items = await _load();
        change(items);
        await _save(items);
        return items;
      });

  static Future<List<Reminder>> _load() async {
    final f = await _file();
    final backup = File('${f.path}.bak');
    var items = <Reminder>[];
    var intact = false;
    if (await f.exists()) {
      (items, intact) = _parse(await f.readAsBytes());
      if (intact) return items;
      await f.copy('${f.path}.damaged');
    }
    if (items.isEmpty && await backup.exists()) {
      (items, _) = _parse(await backup.readAsBytes());
    }
    if (items.isNotEmpty) await _write(f, items);
    return items;
  }

  /// The readable reminders, and whether that is all of them.
  static (List<Reminder>, bool) _parse(List<int> bytes) {
    final items = <Reminder>[];
    var intact = true;
    try {
      for (final e in jsonDecode(utf8.decode(bytes)) as List) {
        try {
          items.add(Reminder.fromJson(e as Map<String, dynamic>));
        } catch (_) {
          intact = false;
        }
      }
    } catch (_) {
      intact = false;
    }
    return (items, intact);
  }

  static Future<void> _save(List<Reminder> items) async {
    final f = await _file();
    await f.parent.create(recursive: true);
    if (await f.exists()) await f.rename('${f.path}.bak');
    await _write(f, items);
  }

  static Future<void> _write(File f, List<Reminder> items) async {
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(
      jsonEncode(items.map((e) => e.toJson()).toList()),
      flush: true,
    );
    await tmp.rename(f.path);
  }

  /// Everything due until this time has rung (Windows).
  static Future<DateTime?> lastRung() async {
    final f = await _rungFile();
    return await f.exists() ? DateTime.tryParse(await f.readAsString()) : null;
  }

  static Future<void> setLastRung(DateTime t) async =>
      (await _rungFile()).writeAsString(t.toIso8601String());

  static Future<File> _rungFile() async =>
      File('${(await _file()).parent.path}/rung');

  static int newId(List<Reminder> items) {
    var max = 0;
    for (final r in items) {
      if (r.id > max) max = r.id;
    }
    return max + 1;
  }
}
