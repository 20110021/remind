import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'reminder.dart';
import 'theme.dart';

class Draft {
  Draft(this.title, this.at, this.repeat);
  final String title;
  final DateTime at;
  final Repeat repeat;
}

Future<Draft?> showEditSheet(BuildContext context, {Reminder? initial}) {
  return showModalBottomSheet<Draft>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 560),
    barrierColor: Colors.black.withValues(alpha: 0.18),
    builder: (_) => _EditSheet(initial: initial),
  );
}

class _EditSheet extends StatefulWidget {
  const _EditSheet({this.initial});
  final Reminder? initial;

  @override
  State<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<_EditSheet> {
  late final TextEditingController _title;
  late DateTime _at;
  late Repeat _repeat;
  bool _dateTouched = false;

  @override
  void initState() {
    super.initState();
    final r = widget.initial;
    _title = TextEditingController(text: r?.title ?? '');
    _title.addListener(() => setState(() {}));
    if (r != null) {
      _at = r.repeat == Repeat.none ? r.at : r.nextAfter(DateTime.now());
      _repeat = r.repeat;
    } else {
      final n = DateTime.now();
      _at = DateTime(n.year, n.month, n.day, n.hour + 1);
      _repeat = Repeat.none;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  bool get _canSave => _title.text.trim().isNotEmpty;

  void _save() {
    if (!_canSave) return;
    Navigator.of(context).pop(Draft(_title.text.trim(), _at, _repeat));
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _at,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 10),
    );
    if (d == null) return;
    setState(() {
      _dateTouched = true;
      _at = DateTime(d.year, d.month, d.day, _at.hour, _at.minute);
    });
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_at),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (t == null) return;
    setState(() {
      _at = widget.initial == null && !_dateTouched
          ? nextAt(DateTime.now(), t.hour, t.minute)
          : DateTime(_at.year, _at.month, _at.day, t.hour, t.minute);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final inset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(28, 32, 28, 24 + inset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _title,
            autofocus: widget.initial == null,
            style: TextStyle(fontSize: 20, color: p.text, height: 1.4),
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(
              hintText: '标题',
              hintStyle: TextStyle(color: p.faint),
              border: InputBorder.none,
              isCollapsed: true,
            ),
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              _Pill(
                label: _dateLabel(_at),
                onTap: _pickDate,
                filled: true,
              ),
              const SizedBox(width: 10),
              _Pill(label: formatTime(_at), onTap: _pickTime, filled: true),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final r in Repeat.values)
                _Pill(
                  label: repeatLabels[r]!,
                  filled: _repeat == r,
                  dim: _repeat != r,
                  onTap: () => setState(() => _repeat = r),
                ),
            ],
          ),
          const SizedBox(height: 32),
          Align(
            alignment: Alignment.centerRight,
            child: _Pill(
              label: '保存',
              filled: _canSave,
              dim: !_canSave,
              onTap: _canSave ? _save : null,
              wide: true,
            ),
          ),
        ],
      ),
    );
  }
}

/// Adds the weekday only when the date label does not already imply it.
String _dateLabel(DateTime t) {
  final d = formatDate(t);
  if (d.endsWith('日')) return '$d  ${weekdayOf(t)}';
  return d;
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.onTap,
    this.filled = false,
    this.dim = false,
    this.wide = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool filled;
  final bool dim;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Material(
      color: filled ? p.fill : Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: wide ? 22 : 14, vertical: 9),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              color: dim ? p.muted : p.text,
            ),
          ),
        ),
      ),
    );
  }
}
