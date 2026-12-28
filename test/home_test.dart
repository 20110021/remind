import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remind/format.dart';
import 'package:remind/main.dart';
import 'package:remind/notifier.dart';
import 'package:remind/reminder.dart';
import 'package:remind/store.dart';

import 'fakes.dart';

/// Lets real file access finish, which takes a frame for every step. Whatever
/// is left over would block the next test for good.
Future<void> _settle(WidgetTester tester) async {
  var idle = 0;
  for (var i = 0; i < 40 || idle < 5; i++) {
    if (i == 2000) fail('still busy');
    idle = Store.busy || Notifier.busy ? 0 : idle + 1;
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 4)));
    await tester.pump(const Duration(milliseconds: 40));
  }
}

Future<void> _open(WidgetTester tester, List<Reminder> items) async {
  tester.view
    ..physicalSize = const Size(412, 915)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.runAsync(() => Store.update((all) => all.addAll(items)));
  await tester.pumpWidget(const RemindApp());
  await _settle(tester);
}

final _later = DateTime.now().add(const Duration(days: 1));

void main() {
  setUp(setUpFakes);

  testWidgets('an edit survives a reload behind the sheet', (tester) async {
    await _open(tester, [Reminder(id: 1, title: 'old', at: _later)]);
    await tester.tap(find.text('old'));
    await _settle(tester);
    Notifier.changes.value++;
    await _settle(tester);

    await tester.enterText(find.byType(TextField), 'new');
    await tester.pump();
    await tester.tap(find.text('保存'));
    await _settle(tester);
    expect(find.text('new'), findsOneWidget);
    expect((readStored().single as Map)['title'], 'new');
  });

  testWidgets('saving keeps what a notification changed', (tester) async {
    await _open(tester, [
      Reminder(id: 1, title: 'a', at: _later),
      Reminder(id: 2, title: 'b', at: _later),
    ]);
    await tester.runAsync(() => Store.update(
        (items) => items.firstWhere((e) => e.id == 1).done = true));

    await tester.tap(find.text('b'));
    await _settle(tester);
    await tester.enterText(find.byType(TextField), 'c');
    await tester.pump();
    await tester.tap(find.text('保存'));
    await _settle(tester);
    final [a as Map, b as Map] = readStored();
    expect(a['done'], isTrue);
    expect(b['title'], 'c');
  });

  testWidgets('undo after adding gives no two reminders the same id',
      (tester) async {
    await _open(tester, [Reminder(id: 1, title: 'a', at: _later)]);
    await tester.drag(find.text('a'), const Offset(-400, 0));
    await _settle(tester);
    expect(find.text('a'), findsNothing);
    await tester.runAsync(() => Store.update((items) => items
        .add(Reminder(id: Store.newId(items), title: 'b', at: _later))));

    await tester.tap(find.text('撤销'));
    await _settle(tester);
    expect({for (final r in readStored()) (r as Map)['id']}, {1, 2});
    expect(find.text('a'), findsOneWidget);
    expect(find.text('b'), findsOneWidget);
  });

  testWidgets('a one-off moved into the past asks for a time instead',
      (tester) async {
    final now = DateTime.now();
    DateTime midnight(int days) => DateTime(now.year, now.month, now.day + days);
    await _open(tester, [Reminder(id: 1, title: 'a', at: midnight(-2))]);
    await tester.tap(find.text('a'));
    await _settle(tester);
    await tester.tap(find.textContaining(formatDate(midnight(-2))).last);
    await _settle(tester);
    await tester.tap(find.text('确定')); // Today, still at 00:00.
    await _settle(tester);

    await tester.tap(find.text('保存'));
    await _settle(tester);
    expect(find.byType(TimePickerDialog), findsOneWidget);
    await tester.tap(find.text('确定'));
    await _settle(tester);
    await tester.tap(find.text('保存'));
    await _settle(tester);
    expect((readStored().single as Map)['at'], midnight(1).toIso8601String());
  });

  testWidgets('renaming a monthly reminder keeps its day', (tester) async {
    final at = DateTime(2026, 1, 31, 9);
    await _open(tester,
        [Reminder(id: 1, title: 'a', at: at, repeat: Repeat.monthly)]);
    await tester.tap(find.text('a'));
    await _settle(tester);
    await tester.enterText(find.byType(TextField), 'b');
    await tester.pump();
    await tester.tap(find.text('保存'));
    await _settle(tester);
    expect((readStored().single as Map)['at'], at.toIso8601String());

    // Another time of day keeps it as well.
    await tester.tap(find.text('b'));
    await _settle(tester);
    await tester.tap(find.text('09:00'));
    await _settle(tester);
    final dial = find.byWidgetPredicate((w) =>
        w is CustomPaint && '${w.painter.runtimeType}'.contains('Dial'));
    await tester.tapAt(tester.getCenter(dial) + const Offset(100, 0));
    await _settle(tester);
    await tester.tap(find.text('确定'));
    await _settle(tester);
    await tester.tap(find.text('保存'));
    await _settle(tester);
    final moved = DateTime.parse((readStored().single as Map)['at'] as String);
    expect(moved.hour, isNot(9));
    expect(DateTime(moved.year, moved.month, moved.day), DateTime(2026, 1, 31));
  });

  testWidgets('the list follows the clock', (tester) async {
    await _open(tester, [Reminder(id: 1, title: 'a', at: _later)]);
    final before = tester.element(find.text('a')).widget;
    await tester.pump(const Duration(minutes: 1));
    expect(tester.element(find.text('a')).widget, isNot(same(before)));
    await _settle(tester);
  });

  testWidgets('right click deletes and Ctrl+N adds', (tester) async {
    await _open(tester, [Reminder(id: 1, title: 'a', at: _later)]);
    await tester.tap(find.text('a'), buttons: kSecondaryButton);
    await _settle(tester);
    await tester.tap(find.text('删除'));
    await _settle(tester);
    expect(readStored(), isEmpty);
    expect(find.text('撤销'), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await _settle(tester);
    expect(find.text('保存'), findsOneWidget);
  });

  testWidgets('targets are large, labelled and readable', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester, [
      Reminder(id: 1, title: 'a', at: _later),
      Reminder(id: 2, title: 'b', at: _later, repeat: Repeat.daily),
    ]);
    expect(find.bySemanticsLabel('完成'), findsOneWidget);
    expect(find.bySemanticsLabel('跳过这次'), findsOneWidget);
    expect(find.bySemanticsLabel('新建'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));

    // A tap beside the circle still ticks it.
    await tester.tapAt(tester.getCenter(find.bySemanticsLabel('完成')) +
        const Offset(-20, 20));
    await _settle(tester);
    expect((readStored().first as Map)['done'], isTrue);
    semantics.dispose();
  });

  testWidgets('the add button stays beside the list', (tester) async {
    await _open(tester, [Reminder(id: 1, title: 'a', at: _later)]);
    tester.view.physicalSize = const Size(1600, 900);
    await _settle(tester);
    expect(tester.getCenter(find.byIcon(Icons.add_rounded)).dx,
        inInclusiveRange(800, 1080));
  });
}
