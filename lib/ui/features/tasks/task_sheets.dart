import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../data/repositories.dart';
import '../../../domain/models.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/every_picker.dart';

/// The "New task" form: Tasks "+ New", Today's empty state and the widget's "+".
Future<void> showQuickAddTask(BuildContext context) {
  final repo = context.read<TasksRepository>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _TaskForm(
      title: 'New task',
      submitLabel: 'Add task',
      onSubmit: (title, repeat, top, remindAt, again) async {
        final starred = await repo.add(title, repeatDaily: repeat, top: top, remindAt: remindAt, repeat: again);
        if (!starred && context.mounted) showSnack(context, 'Only 3 can be starred. Added without a star.');
      },
    ),
  );
}

/// Edit title, repeat, star and reminder; delete.
Future<void> showTaskEditor(BuildContext context, Task task) {
  final repo = context.read<TasksRepository>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _TaskForm(
      title: 'Edit task',
      submitLabel: 'Save',
      initial: task,
      onSubmit: (title, repeat, top, remindAt, again) async {
        await repo.edit(task.id, title: title, repeatDaily: repeat, remindAt: remindAt, repeat: again);
        if (top != task.isTop3) {
          final ok = await repo.setTop(task.id, top);
          if (!ok && context.mounted) showSnack(context, 'Only 3 can be starred. Unstar one first.');
        }
      },
      onDelete: () async {
        await repo.delete(task.id);
        if (context.mounted) {
          showSnack(context, 'Task deleted', action: 'Undo', onAction: () => repo.restore(task));
        }
      },
    ),
  );
}

/// Picks a reminder. Daily tasks only need a time; others get a date first.
/// A time already passed today moves to tomorrow (when no date was asked).
Future<DateTime?> pickTaskReminder(BuildContext context, {DateTime? initial, required bool daily}) async {
  final now = DateTime.now();
  final start = initial ?? now.add(const Duration(hours: 1));
  var day = DateTime(now.year, now.month, now.day);
  if (!daily) {
    final picked = await showDatePicker(
      context: context,
      initialDate: start.isBefore(now) ? now : start,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked == null || !context.mounted) return null;
    day = picked;
  }
  final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: start.hour, minute: start.minute));
  if (t == null) return null;
  var at = DateTime(day.year, day.month, day.day, t.hour, t.minute);
  if (!at.isAfter(now)) {
    if (!daily && day != DateTime(now.year, now.month, now.day)) return at;
    at = at.add(const Duration(days: 1)); // that time has passed today: tomorrow
  }
  return at;
}

class _TaskForm extends StatefulWidget {
  const _TaskForm({
    required this.title,
    required this.submitLabel,
    required this.onSubmit,
    this.initial,
    this.onDelete,
  });

  final String title;
  final String submitLabel;
  final Task? initial;
  final Future<void> Function(String title, bool repeat, bool top, DateTime? remindAt, TaskRepeat? again) onSubmit;
  final Future<void> Function()? onDelete;

  @override
  State<_TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends State<_TaskForm> {
  late final _text = TextEditingController(text: widget.initial?.title ?? '');
  late bool _repeat = widget.initial?.repeatDaily ?? false;
  late bool _top = widget.initial?.isTop3 ?? false;
  late DateTime? _remindAt = widget.initial?.remindAt;

  // Repeat-daily tasks: remind again every [_every] minutes until [_until].
  late bool _again = widget.initial?.interval ?? false;
  late int _every = (widget.initial?.remindEvery ?? 0) > 0 ? widget.initial!.remindEvery : 60;
  late String _until = widget.initial?.remindUntil ?? '21:00';
  bool _everyOk = true; // false while a typed Custom value is out of range

  bool get _canRepeat => _repeat && _remindAt != null;

  int get _untilMinutes {
    final p = _until.split(':');
    return int.parse(p[0]) * 60 + int.parse(p[1]);
  }

  int get _fromMinutes => _remindAt!.hour * 60 + _remindAt!.minute;

  bool get _rangeValid => _untilMinutes > _fromMinutes;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    final again = _canRepeat && _again;
    if (again && !_rangeValid) {
      showSnack(context, '"Until" has to be after the reminder time.');
      return;
    }
    if (again && !_everyOk) {
      showSnack(context, 'Enter $minEvery to $maxEvery minutes between reminders.');
      return;
    }
    Navigator.of(context).pop();
    await widget.onSubmit(t, _repeat, _top, _remindAt, again ? TaskRepeat(_every, _until) : null);
  }

  Future<void> _pickUntil() async {
    final p = _until.split(':');
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1])));
    if (t != null && mounted) setState(() => _until = '${twoDigits(t.hour)}:${twoDigits(t.minute)}');
  }

  Future<void> _pickReminder() async {
    final at = await pickTaskReminder(context, initial: _remindAt, daily: _repeat);
    if (at != null && mounted) setState(() => _remindAt = at);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final past = _remindAt != null && !_repeat && _remindAt!.isBefore(DateTime.now());
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + inset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: context.type.headlineSmall),
            const SizedBox(height: 16),
            TextField(
              controller: _text,
              autofocus: widget.initial == null,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              maxLength: maxTitleLength,
              decoration: const InputDecoration(hintText: 'What needs doing?', counterText: ''),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _repeat,
              onChanged: (v) => setState(() => _repeat = v),
              title: const Text('Repeat daily'),
              subtitle: const Text('Comes back undone every morning'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _top,
              onChanged: (v) => setState(() => _top = v),
              title: const Text('In my top 3'),
              subtitle: const Text('Shown on Today and on the pause screen'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                _remindAt == null ? Icons.notifications_none_rounded : Icons.notifications_active_outlined,
                color: _remindAt == null ? null : c.warn,
              ),
              title: const Text('Reminder'),
              subtitle: Text(
                _remindAt == null
                    ? 'Off'
                    : past
                        ? '${formatReminder(_remindAt!, daily: false)} (passed)'
                        : formatReminder(_remindAt!, daily: _repeat),
                style: past ? TextStyle(color: c.muted) : null,
              ),
              trailing: _remindAt == null
                  ? null
                  : IconButton(
                      tooltip: 'Remove reminder',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(() => _remindAt = null),
                    ),
              onTap: _pickReminder,
            ),
            // A repeat-daily reminder can come again every few minutes, like a habit's.
            if (_canRepeat) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _again,
                onChanged: (v) => setState(() => _again = v),
                title: const Text('Remind again'),
                subtitle: Text(
                  _again ? 'Until ${formatClock(_until)}, stops once it\'s done' : 'Every few minutes until a set time',
                ),
              ),
              if (_again) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Until'),
                  trailing: Text(formatClock(_until), style: context.type.titleMedium),
                  onTap: _pickUntil,
                ),
                EveryPicker(
                  every: _every,
                  onChanged: (m) => setState(() {
                    _everyOk = m != null;
                    if (m != null) _every = m;
                  }),
                ),
                const SizedBox(height: 8),
                Text(
                  _rangeValid
                      ? '${(_untilMinutes - _fromMinutes) ~/ _every + 1} reminders a day.'
                      : '"Until" has to be after the reminder time.',
                  style: context.type.bodySmall?.copyWith(color: _rangeValid ? null : c.bad),
                ),
              ],
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                if (widget.onDelete != null)
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: c.bad),
                    onPressed: () async {
                      Navigator.of(context).pop();
                      await widget.onDelete!();
                    },
                    child: const Text('Delete'),
                  ),
                const Spacer(),
                FilledButton(onPressed: _submit, child: Text(widget.submitLabel)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
