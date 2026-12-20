import 'reminder.dart';

const _weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

String two(int n) => n.toString().padLeft(2, '0');

String formatTime(DateTime t) => '${two(t.hour)}:${two(t.minute)}';

String formatDate(DateTime t, {DateTime? now}) {
  now ??= DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final diff = day.difference(today).inDays;
  if (diff == 0) return '今天';
  if (diff == 1) return '明天';
  if (diff == -1) return '昨天';
  if (diff > 1 && diff < 7) return _weekdays[t.weekday - 1];
  if (t.year == now.year) return '${t.month}月${t.day}日';
  return '${t.year}年${t.month}月${t.day}日';
}

String formatWhen(Reminder r, {DateTime? now}) {
  now ??= DateTime.now();
  final next = r.done ? r.at : r.nextAfter(now);
  final base = '${formatDate(next, now: now)} ${formatTime(next)}';
  if (r.repeat == Repeat.none) return base;
  return '$base · ${repeatLabels[r.repeat]}';
}

String weekdayOf(DateTime t) => _weekdays[t.weekday - 1];
