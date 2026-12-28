import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Actions;

import 'actions.dart';
import 'edit_sheet.dart';
import 'format.dart';
import 'notifier.dart';
import 'reminder.dart';
import 'store.dart';
import 'theme.dart';

const _maxWidth = 560.0;

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  List<Reminder> _items = [];
  bool _showDone = false;
  int _latest = 0;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Notifier.changes.addListener(_reload);
    _reload();
    _nextMinute();
  }

  @override
  void dispose() {
    _clock?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    Notifier.changes.removeListener(_reload);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reload();
  }

  /// Keeps "今天" and what is overdue right while the list stays open.
  void _nextMinute() {
    final now = DateTime.now();
    final next =
        DateTime(now.year, now.month, now.day, now.hour, now.minute + 1);
    _clock = Timer(next.difference(now), () {
      setState(() {});
      _nextMinute();
    });
  }

  Future<void> _reload() => _show(Store.load());

  /// Calls to [Store] finish in order, so only the latest has the last word.
  Future<void> _show(Future<List<Reminder>> loading) async {
    final n = ++_latest;
    final items = await loading;
    if (mounted && n == _latest) setState(() => _items = items);
  }

  /// Changes the stored reminder with [id]; returns null if it is gone.
  Future<Reminder?> _change(int id, void Function(Reminder r) change) async {
    Reminder? found;
    await _show(Store.update((items) {
      for (final r in items.where((e) => e.id == id)) {
        change(r);
        found = r;
      }
    }));
    return found;
  }

  Future<void> _add() async {
    final d = await showEditSheet(context);
    if (d == null) return;
    late Reminder r;
    await _show(Store.update((items) {
      r = Reminder(
        id: Store.newId(items),
        title: d.title,
        at: d.at,
        repeat: d.repeat,
      );
      items.add(r);
    }));
    await Notifier.schedule(r);
  }

  Future<void> _edit(Reminder old) async {
    final d = await showEditSheet(context, initial: old);
    if (d == null) return;
    final r = await _change(old.id, (r) {
      r.title = d.title;
      if (!d.moved) return;
      r
        ..at = d.at
        ..repeat = d.repeat
        ..skipUntil = d.skipUntil
        ..snoozedUntil = null
        ..done = false;
    });
    if (r == null) return;
    if (d.moved) await Notifier.cancelSnooze(r.id);
    await Notifier.schedule(r);
  }

  Future<void> _toggle(Reminder old) async {
    final r = await _change(old.id, (r) => toggleFromList(r, DateTime.now()));
    if (r == null) return;
    await Notifier.cancelSnooze(r.id);
    await Notifier.schedule(r);
  }

  Future<void> _menu(Reminder r, Offset at) async {
    final all = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final delete = await showMenu<bool>(
      context: context,
      position: RelativeRect.fromRect(at & Size.zero, Offset.zero & all.size),
      items: const [PopupMenuItem(value: true, child: Text('删除'))],
    );
    if (delete == true) await _delete(r);
  }

  Future<void> _delete(Reminder r) async {
    final index = _items.indexOf(r);
    // A swiped row has to leave the list at once.
    setState(() => _items = [..._items]..remove(r));
    await _show(Store.update(
        (items) => items.removeWhere((e) => e.id == r.id)));
    await Notifier.cancel(r.id);
    if (!mounted) return;
    final p = Palette.of(context);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
        content: Text('已删除', style: TextStyle(color: p.text)),
        backgroundColor: p.fill,
        elevation: 0,
        behavior: SnackBarBehavior.floating,
        width: 320,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        action: SnackBarAction(
          label: '撤销',
          textColor: p.text,
          onPressed: () async {
            var back = r;
            await _show(Store.update((items) {
              // A reminder added since may have taken the id.
              if (items.any((e) => e.id == r.id)) {
                back = r.withId(Store.newId(items));
              }
              items.insert(index.clamp(0, items.length), back);
            }));
            await Notifier.schedule(back);
          },
        ),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final now = DateTime.now();
    final active = _items.where((e) => !e.done).toList()
      ..sort((a, b) => a.nextAfter(now).compareTo(b.nextAfter(now)));
    final done = _items.where((e) => e.done).toList()
      ..sort((a, b) => b.at.compareTo(a.at));

    // Beside the list, however wide the window is.
    final margin = (MediaQuery.sizeOf(context).width - _maxWidth) / 2;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): _add,
      },
      child: Focus(autofocus: true, child: _page(p, now, active, done, margin)),
    );
  }

  Widget _page(Palette p, DateTime now, List<Reminder> active,
      List<Reminder> done, double margin) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxWidth),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 48, 16, 120),
              children: [
                for (final r in active) _row(r, now),
                if (done.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => setState(() => _showDone = !_showDone),
                      style: TextButton.styleFrom(
                        foregroundColor: p.muted,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      child: Text('已完成 ${done.length}',
                          style: const TextStyle(fontSize: 13)),
                    ),
                  ),
                  if (_showDone) for (final r in done) _row(r, now),
                ],
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: Padding(
        padding: EdgeInsets.fromLTRB(8, 8, 8 + (margin > 0 ? margin : 0), 8),
        child: SizedBox(
          width: 56,
          height: 56,
          child: Material(
            color: p.fill,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _add,
              child: Icon(
                Icons.add_rounded,
                color: p.text,
                size: 26,
                semanticLabel: '新建',
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(Reminder r, DateTime now) {
    final p = Palette.of(context);
    final overdue =
        !r.done && r.repeat == Repeat.none && r.at.isBefore(now);

    return Dismissible(
      key: ValueKey(r.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => _delete(r),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: Icon(Icons.delete_outline_rounded, color: p.muted, size: 22),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _edit(r),
        onSecondaryTapUp: (d) => _menu(r, d.globalPosition),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(2, 12, 12, 12),
          child: Row(
            children: [
              _Check(
                done: r.done,
                label: r.repeat == Repeat.none ? '完成' : '跳过这次',
                onTap: () => _toggle(r),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.title,
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.35,
                          color: r.done ? p.muted : p.text,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        formatWhen(r, now: now),
                        style: TextStyle(
                          fontSize: 13,
                          color: overdue ? p.text : p.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Check extends StatelessWidget {
  const _Check({required this.done, required this.label, required this.onTap});
  final bool done;

  /// For screen readers.
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      container: true,
      button: true,
      checked: done,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox.square(
          dimension: 48,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? p.line : Colors.transparent,
                border: Border.all(color: p.line, width: 1.5),
              ),
              child: done
                  ? Icon(Icons.check_rounded, size: 14, color: p.bg)
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}
