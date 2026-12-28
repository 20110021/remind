import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:remind/reminder.dart';
import 'package:remind/store.dart';

import 'fakes.dart';

Reminder _reminder(int id) =>
    Reminder(id: id, title: 'r$id', at: DateTime(2026, 1, id, 9));

List<int> _ids(List<Reminder> items) => [for (final r in items) r.id];

void main() {
  setUp(setUpFakes);

  test('changes made at the same time are all kept', () async {
    await Future.wait([
      for (var i = 0; i < 10; i++)
        Store.update((items) => items.add(_reminder(Store.newId(items)))),
    ]);
    expect(_ids(await Store.load()), [for (var i = 1; i <= 10; i++) i]);
  });

  test('a damaged file falls back to the previous version', () async {
    await Store.update((items) => items.add(_reminder(1)));
    await Store.update((items) => items.add(_reminder(2)));
    stored.writeAsBytesSync([0, 0, 255]);

    expect(_ids(await Store.load()), [1]);
    await Store.update((items) => items.add(_reminder(3)));
    expect(_ids(await Store.load()), [1, 3]);
    expect(File('${stored.path}.damaged').readAsBytesSync(), [0, 0, 255]);
  });

  test('one unreadable reminder leaves the others alone', () async {
    await Store.update((items) => items.addAll([_reminder(1), _reminder(2)]));
    stored.writeAsStringSync(
        stored.readAsStringSync().replaceFirst('"none"', '"yearly"'));
    expect(_ids(await Store.load()), [2]);
  });

  test('a file lost while saving falls back to the previous version',
      () async {
    await Store.update((items) => items.add(_reminder(1)));
    stored.renameSync('${stored.path}.bak');
    expect(_ids(await Store.load()), [1]);
  });

  test('the last ring outlives the app', () async {
    expect(await Store.lastRung(), isNull);
    final t = DateTime(2026, 1, 1, 9);
    await Store.setLastRung(t);
    expect(await Store.lastRung(), t);
  });
}
