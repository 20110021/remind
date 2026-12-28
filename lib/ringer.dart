import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'actions.dart';
import 'notifier.dart';
import 'reminder.dart';
import 'store.dart';

/// Rings due reminders in the app's own window while it runs on Windows, where
/// system toasts can fail silently. Toasts only cover the time it is not
/// running, and what is still unanswered rings when it starts.
class Ringer {
  static const _system = MethodChannel('remind/system');

  /// How long before a reminder is due its toast is withdrawn, so that the two
  /// never show together.
  static const _lead = Duration(seconds: 2);

  /// Timers can drift or stall while the computer sleeps, so look regularly.
  static const _longestWait = Duration(seconds: 20);

  static DateTime _checked = DateTime.now();

  /// Whether [_checked] should outlive the app. While nothing rings and nothing
  /// changes, an older time serves as well.
  static bool _remember = true;
  static Timer? _timer;
  static bool _checking = false;
  static bool _checkAgain = false;

  static final _queue = <Reminder>[];
  static bool _showing = false;

  static Future<void> start() async {
    _checked = await Store.lastRung() ?? DateTime.now();
    Notifier.onScheduleChanged = () {
      _remember = true;
      _tick();
    };
    unawaited(_tick());
  }

  static Future<void> _tick() async {
    if (_checking) {
      _checkAgain = true;
      return;
    }
    _checking = true;
    _timer?.cancel();
    var wait = _longestWait;
    try {
      do {
        _checkAgain = false;
        wait = await _check();
      } while (_checkAgain);
    } catch (e) {
      debugPrint('ringer: $e');
    } finally {
      _checking = false;
      _timer = Timer(wait, _tick);
    }
  }

  /// Rings what became due since the last check; returns when to look again.
  static Future<Duration> _check() async {
    final items = await Store.load();
    final now = DateTime.now();
    final from = _checked.isAfter(now) ? now : _checked;
    _checked = now;

    final due = items.where((r) => r.isDue(from, now)).toList();
    if (due.isNotEmpty) {
      _queue.addAll(due);
      unawaited(_system
          .invokeMethod<void>('chime')
          .catchError((Object e) => debugPrint('chime: $e')));
      unawaited(_showQueue());
    }
    if (due.isNotEmpty || _remember) {
      _remember = false;
      await Store.setLastRung(now);
    }

    final soon = now.add(_lead);
    for (final r in items) {
      if (r.isDue(from, soon)) await Notifier.withdraw(r, soon);
    }

    var wait = _longestWait;
    for (final r in items) {
      final next = r.nextDue(now);
      if (next == null) continue;
      var left = next.difference(DateTime.now());
      if (left > _lead) left -= _lead;
      if (left < wait) wait = left;
    }
    return wait.isNegative ? Duration.zero : wait;
  }

  /// One window at a time; the next one opens when the current is answered.
  static Future<void> _showQueue() async {
    if (_showing) return;
    _showing = true;
    while (_queue.isNotEmpty) {
      final r = _queue.removeAt(0);
      try {
        final answer = await _system.invokeMethod<String>('alert', r.title);
        if (answer == 'done') await Actions.completeFired(r.id);
        if (answer == 'snooze') await Actions.snooze(r.id);
        Notifier.changes.value++;
      } catch (e) {
        debugPrint('alert: $e');
        await Notifier.showNow(r);
      }
    }
    _showing = false;
  }
}
