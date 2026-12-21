import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remind/notifier.dart';
import 'package:remind/reminder.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a scheduled reminder is queued by the system', (_) async {
    await Notifier.init();
    expect(Notifier.initialized, isTrue);

    final r = Reminder(
      id: 900,
      title: 'test',
      at: DateTime.now().add(const Duration(hours: 1)),
    );
    await Notifier.schedule(r);
    expect(await Notifier.pendingIds(), contains(900 * 64));

    await Notifier.snooze(r, const Duration(minutes: 10));
    expect(await Notifier.pendingIds(), contains(900 * 64 + 63));

    await Notifier.cancel(r.id);
    final left = await Notifier.pendingIds();
    expect(left, isNot(contains(900 * 64)));
    expect(left, isNot(contains(900 * 64 + 63)));
  });

  testWidgets('a daily reminder is queued', (_) async {
    await Notifier.init();
    final r = Reminder(
      id: 901,
      title: 'daily',
      at: DateTime.now().add(const Duration(hours: 2)),
      repeat: Repeat.daily,
    );
    await Notifier.schedule(r);
    expect(await Notifier.pendingIds(), contains(901 * 64));
    await Notifier.cancel(r.id);
  });
}
