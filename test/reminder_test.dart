import 'package:flutter_test/flutter_test.dart';
import 'package:remind/actions.dart';
import 'package:remind/format.dart';
import 'package:remind/reminder.dart';

void main() {
  test('one-off next is its own time', () {
    final r = Reminder(id: 1, title: 'a', at: DateTime(2026, 1, 1, 9));
    expect(r.nextAfter(DateTime(2026, 5, 1)), DateTime(2026, 1, 1, 9));
  });

  test('daily rolls to the next day after the time passes', () {
    final r = Reminder(
        id: 1, title: 'a', at: DateTime(2026, 1, 1, 9), repeat: Repeat.daily);
    expect(r.nextAfter(DateTime(2026, 3, 10, 8)), DateTime(2026, 3, 10, 9));
    expect(r.nextAfter(DateTime(2026, 3, 10, 10)), DateTime(2026, 3, 11, 9));
  });

  test('weekly keeps the weekday', () {
    final r = Reminder(
        id: 1, title: 'a', at: DateTime(2026, 12, 21, 9), repeat: Repeat.weekly);
    final n = r.nextAfter(DateTime(2027, 1, 6));
    expect(n.weekday, DateTime.monday);
    expect(n, DateTime(2027, 1, 11, 9));
  });

  test('monthly on the 31st clamps short months without drifting', () {
    final r = Reminder(
        id: 1, title: 'a', at: DateTime(2026, 1, 31, 9), repeat: Repeat.monthly);
    expect(r.nextAfter(DateTime(2026, 2, 1)), DateTime(2026, 2, 28, 9));
    expect(r.nextAfter(DateTime(2026, 3, 1)), DateTime(2026, 3, 31, 9));
  });

  test('daily across a DST-free month boundary', () {
    final r = Reminder(
        id: 1, title: 'a', at: DateTime(2026, 1, 31, 23, 30), repeat: Repeat.daily);
    expect(r.nextAfter(DateTime(2026, 2, 1)), DateTime(2026, 2, 1, 23, 30));
  });

  test('ticking a repeating reminder skips only the upcoming occurrence', () {
    final r = Reminder(
        id: 1, title: 'a', at: DateTime(2026, 1, 1, 9), repeat: Repeat.daily);
    final now = DateTime(2026, 3, 10, 8);
    toggleFromList(r, now);
    expect(r.done, isFalse);
    expect(r.nextAfter(now), DateTime(2026, 3, 11, 9));
  });

  test('ticking a one-off toggles done', () {
    final r = Reminder(id: 1, title: 'a', at: DateTime(2026, 1, 1, 9));
    toggleFromList(r, DateTime(2026, 1, 1));
    expect(r.done, isTrue);
    toggleFromList(r, DateTime(2026, 1, 1));
    expect(r.done, isFalse);
  });

  test('json round trip', () {
    final r = Reminder(
      id: 7,
      title: '喝水',
      at: DateTime(2026, 1, 1, 9),
      repeat: Repeat.weekly,
      skipUntil: DateTime(2026, 2, 1),
    );
    final back = Reminder.fromJson(r.toJson());
    expect(back.toJson(), r.toJson());
  });

  test('date labels', () {
    final now = DateTime(2026, 12, 21, 10); // Monday
    expect(formatDate(DateTime(2026, 12, 21, 18), now: now), '今天');
    expect(formatDate(DateTime(2026, 12, 22), now: now), '明天');
    expect(formatDate(DateTime(2026, 12, 24), now: now), '周四');
    expect(formatDate(DateTime(2026, 12, 30), now: now), '12月30日');
    expect(formatDate(DateTime(2027, 1, 3), now: now), '2027年1月3日');
  });

  test('picking a time for a new reminder lands on the nearest future day', () {
    final late = DateTime(2026, 12, 21, 23, 30);
    expect(nextAt(late, 23, 45), DateTime(2026, 12, 21, 23, 45));
    expect(nextAt(late, 8, 0), DateTime(2026, 12, 22, 8, 0));
    expect(nextAt(late, 23, 30), DateTime(2026, 12, 22, 23, 30));
    expect(nextAt(DateTime(2026, 12, 31, 22), 9, 0), DateTime(2027, 1, 1, 9));
  });
}
