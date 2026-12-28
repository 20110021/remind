enum Repeat { none, daily, weekly, monthly }

const repeatLabels = {
  Repeat.none: '不重复',
  Repeat.daily: '每天',
  Repeat.weekly: '每周',
  Repeat.monthly: '每月',
};

/// The first [hour]:[minute] strictly after [now]: today if still ahead,
/// otherwise tomorrow.
DateTime nextAt(DateTime now, int hour, int minute) {
  final today = DateTime(now.year, now.month, now.day, hour, minute);
  if (today.isAfter(now)) return today;
  return DateTime(now.year, now.month, now.day + 1, hour, minute);
}

class Reminder {
  Reminder({
    required this.id,
    required this.title,
    required this.at,
    this.repeat = Repeat.none,
    this.done = false,
    this.skipUntil,
    this.snoozedUntil,
  });

  final int id;
  String title;

  /// For one-off reminders this is the due time. For repeating reminders it
  /// is the anchor that defines time of day / weekday / day of month.
  DateTime at;
  Repeat repeat;
  bool done;

  /// What was due before this has been skipped or answered.
  DateTime? skipUntil;

  /// Rings once more at this time.
  DateTime? snoozedUntil;

  /// The next time this reminder fires at or after [from].
  DateTime nextAfter(DateTime from) {
    if (repeat == Repeat.none) return at;
    final s = skipUntil;
    if (s != null && s.isAfter(from)) from = s;
    var t = at;
    var i = 0;
    while (t.isBefore(from)) {
      i++;
      t = occurrence(i);
    }
    return t;
  }

  /// The next time this rings strictly after [from], or null if it won't.
  DateTime? nextDue(DateTime from) {
    if (done) return null;
    final skip = skipUntil;
    final after = skip != null && skip.isAfter(from) ? skip : from;
    final t = nextAfter(after.add(const Duration(microseconds: 1)));
    final s = snoozedUntil;
    if (s != null && s.isAfter(from) && !(t.isAfter(after) && t.isBefore(s))) {
      return s;
    }
    return t.isAfter(after) ? t : null;
  }

  /// What was due until [now] needs no more ringing.
  void answer(DateTime now) {
    final s = skipUntil;
    if (s == null || s.isBefore(now)) skipUntil = now;
  }

  /// Whether this rings after [from] and no later than [to].
  bool isDue(DateTime from, DateTime to) {
    final t = nextDue(from);
    return t != null && !t.isAfter(to);
  }

  /// The i-th occurrence counted from the anchor (0 = anchor itself).
  DateTime occurrence(int i) {
    switch (repeat) {
      case Repeat.none:
        return at;
      case Repeat.daily:
        return DateTime(at.year, at.month, at.day + i, at.hour, at.minute);
      case Repeat.weekly:
        return DateTime(at.year, at.month, at.day + 7 * i, at.hour, at.minute);
      case Repeat.monthly:
        final m = DateTime(at.year, at.month + i);
        final lastDay = DateTime(m.year, m.month + 1, 0).day;
        final d = at.day > lastDay ? lastDay : at.day;
        return DateTime(m.year, m.month, d, at.hour, at.minute);
    }
  }

  Reminder withId(int id) => Reminder.fromJson({...toJson(), 'id': id});

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'at': at.toIso8601String(),
        'repeat': repeat.name,
        'done': done,
        if (skipUntil != null) 'skipUntil': skipUntil!.toIso8601String(),
        if (snoozedUntil != null)
          'snoozedUntil': snoozedUntil!.toIso8601String(),
      };

  factory Reminder.fromJson(Map<String, dynamic> j) => Reminder(
        id: j['id'] as int,
        title: j['title'] as String,
        at: DateTime.parse(j['at'] as String),
        repeat: Repeat.values.byName(j['repeat'] as String),
        done: j['done'] as bool? ?? false,
        skipUntil: j['skipUntil'] == null
            ? null
            : DateTime.parse(j['skipUntil'] as String),
        snoozedUntil: j['snoozedUntil'] == null
            ? null
            : DateTime.parse(j['snoozedUntil'] as String),
      );
}
