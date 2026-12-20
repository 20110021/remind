import 'notifier.dart';
import 'reminder.dart';
import 'store.dart';

/// Operations shared by the UI and the notification action handler.
class Actions {
  /// "完成" tapped on a notification that just fired.
  static Future<void> completeFired(int id) async {
    final items = await Store.load();
    final i = items.indexWhere((e) => e.id == id);
    if (i < 0) return;
    final r = items[i];
    await Notifier.cancelSnooze(id);
    // A repeating reminder keeps its series; only one-off ones get done.
    if (r.repeat != Repeat.none) return;
    r.done = true;
    await Store.save(items);
  }

  static Future<void> snooze(int id) async {
    final items = await Store.load();
    final i = items.indexWhere((e) => e.id == id);
    if (i < 0) return;
    await Notifier.snooze(items[i], const Duration(minutes: 10));
  }
}

/// List circle tapped. One-off: toggle done. Repeating: skip the upcoming
/// occurrence.
void toggleFromList(Reminder r, DateTime now) {
  if (r.repeat == Repeat.none) {
    r.done = !r.done;
    return;
  }
  r.skipUntil = r.nextAfter(now).add(const Duration(minutes: 1));
}
