import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// The small window that rings on Windows. It runs in an engine of its own, so
/// it only talks to the native side.
class AlertApp extends StatelessWidget {
  const AlertApp({super.key, required this.title});
  final String title;

  static const _channel = MethodChannel('remind/alert');

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Builder(builder: _card),
    );
  }

  Widget _card(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.fromLTRB(24, 22, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, height: 1.35, color: p.text),
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => _channel.invokeMethod<void>('snooze'),
                  style: TextButton.styleFrom(foregroundColor: p.muted),
                  child: const Text('10 分钟后'),
                ),
                const SizedBox(width: 4),
                TextButton(
                  onPressed: () => _channel.invokeMethod<void>('done'),
                  style: TextButton.styleFrom(backgroundColor: p.fill),
                  child: const Text('完成'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
