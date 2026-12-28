import 'notifier.dart';
import 'reminder.dart';
import 'store.dart';

/// Operations shared by the UI and the notification action handler.
class Actions {
  /// "完成" tapped on a notification that just fired.
  static Future<void> completeFired(int id) async {
    await _change(id, (r) {
      r.snoozedUntil = null;
      // A repeating reminder keeps its series; only one-off ones get done.
      if (r.repeat == Repeat.none) r.done = true;
    });
    await Notifier.cancelSnooze(id);
  }

  static Future<void> snooze(int id) async {
    final until = DateTime.now().add(const Duration(minutes: 10));
    final r = await _change(id, (r) => r.snoozedUntil = until);
    if (r != null) await Notifier.snooze(r, until);
  }

  static Future<Reminder?> _change(
      int id, void Function(Reminder r) change) async {
    Reminder? found;
    await Store.update((items) {
      for (final r in items.where((e) => e.id == id)) {
        change(r);
        r.answer(DateTime.now());
        found = r;
      }
    });
    return found;
  }
}

/// List circle tapped. One-off: toggle done. Repeating: skip the upcoming
/// occurrence.
void toggleFromList(Reminder r, DateTime now) {
  r.snoozedUntil = null;
  if (r.repeat == Repeat.none) {
    r.done = !r.done;
    return;
  }
  r.skipUntil = r.nextAfter(now).add(const Duration(minutes: 1));
}
