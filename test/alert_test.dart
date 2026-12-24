import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remind/alert.dart';

void main() {
  testWidgets('a long title fits and both answers are sent', (tester) async {
    // The size of the window in windows/runner/alert_window.cpp.
    tester.view
      ..physicalSize = const Size(360, 148)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sent = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('remind/alert'),
      (call) async {
        sent.add(call.method);
        return null;
      },
    );

    await tester.pumpWidget(AlertApp(title: '很长的标题' * 30));
    await tester.tap(find.text('10 分钟后'));
    await tester.tap(find.text('完成'));
    expect(tester.takeException(), isNull);
    expect(sent, ['snooze', 'done']);
  });
}
