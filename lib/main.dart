import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'alert.dart';
import 'home.dart';
import 'notifier.dart';
import 'ringer.dart';
import 'store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Notifier.init();
  runApp(const RemindApp());
  if (Platform.isWindows) Ringer.start();
  await Notifier.requestPermissions();
  await Notifier.rescheduleAll(await Store.load());
}

/// Entry point of the reminder window, started by the Windows runner.
@pragma('vm:entry-point')
void alertMain(List<String> args) => runApp(AlertApp(title: args.first));

class RemindApp extends StatelessWidget {
  const RemindApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Remind',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const HomePage(),
    );
  }
}
