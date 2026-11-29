import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../core/logical_day.dart';
import '../../../data/repositories.dart';
import '../../../domain/models.dart';
import '../../app_controller.dart';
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
      onSubmit: (title, repeat, top, remindAt, again, startDay) async {
        final starred = await repo.add(
          title,
          repeatDaily: repeat,
          top: top,
          remindAt: remindAt,
          repeat: again,
          startDay: startDay,
        );
        if (!starred && context.mounted) showSnack(context, 'Only 3 can be starred. Added without a star.');
      },
    ),
  );
}

/// Edit title, repeat, schedule, star and reminder; delete.
Future<void> showTaskEditor(BuildContext context, Task task) {
  final repo = context.read<TasksRepository>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _TaskForm(
      title: 'Edit task',
      submitLabel: 'Save',
      initial: task,
      onSubmit: (title, repeat, top, remindAt, again, startDay) async {
        await repo.edit(task.id, title: title, repeatDaily: repeat, remindAt: remindAt, repeat: again, startDay: startDay);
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
/// [from]: a task scheduled for later; the reminder can't be before that date.
Future<DateTime?> pickTaskReminder(BuildContext context, {DateTime? initial, required bool daily, DateTime? from}) async {
  final now = DateTime.now();
  final start = initial ?? now.add(const Duration(hours: 1));
  final first = from ?? DateTime(now.year, now.month, now.day);
  var day = first;
  if (!daily) {
    final picked = await showDatePicker(
      context: context,
      initialDate: start.isBefore(first) ? first : start,
      firstDate: first,
      lastDate: first.add(const Duration(days: 365)),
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

enum _RemindMode { off, once, range }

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
  /// [startDay]: "Schedule for later" day key, or null to show it now.
  final Future<void> Function(
    String title,
    bool repeat,
    bool top,
    DateTime? remindAt,
    TaskRepeat? again,
    String? startDay,
  ) onSubmit;
  final Future<void> Function()? onDelete;

  @override
  State<_TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends State<_TaskForm> {
  late final _text = TextEditingController(text: widget.initial?.title ?? '');
  late bool _repeat = widget.initial?.repeatDaily ?? false;
  // "Schedule for later": off by default. On: shows from [_day] (always after today).
  late bool _later = widget.initial?.scheduledAfter(_today) ?? false;
  // Decided from the task itself, not from _later: this late field is first read when the
  // switch is turned on, and _later is already true then (a new task has no startDay).
  late DateTime _day = (widget.initial?.scheduledAfter(_today) ?? false)
      ? LogicalDay.parse(widget.initial!.startDay!)
      : _tomorrow;
  late bool _top = !_later && (widget.initial?.isTop3 ?? false);
  // Once: [_remindAt]. Repeat: every [_every] minutes from [_from] to [_until], daily until done.
  late _RemindMode _mode = switch (widget.initial) {
    Task t when t.interval => _RemindMode.range,
    Task t when t.remindAt != null => _RemindMode.once,
    _ => _RemindMode.off,
  };
  late DateTime? _remindAt = (widget.initial?.interval ?? false) ? null : widget.initial?.remindAt;
  late String _from = (widget.initial?.interval ?? false)
      ? '${twoDigits(widget.initial!.remindAt!.hour)}:${twoDigits(widget.initial!.remindAt!.minute)}'
      : '09:00';
  late String _until = widget.initial?.remindUntil ?? '21:00';
  late int _every = (widget.initial?.remindEvery ?? 0) > 0 ? widget.initial!.remindEvery : 60;
  bool _everyOk = true; // false while a typed Custom value is out of range

  /// Today's logical day key (the day starts at the reset hour, not midnight).
  String get _today => context.read<AppController>().today;

  DateTime get _tomorrow {
    final t = LogicalDay.parse(_today);
    return DateTime(t.year, t.month, t.day + 1);
  }

  int _minutes(String hhmm) {
    final p = hhmm.split(':');
    return int.parse(p[0]) * 60 + int.parse(p[1]);
  }

  bool get _rangeValid => _minutes(_until) > _minutes(_from);

  int get _slots => _rangeValid ? (_minutes(_until) - _minutes(_from)) ~/ _every + 1 : 0;

  /// Repeat: today's date at the start time; only its time of day is used.
  DateTime get _rangeStart {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day, _minutes(_from) ~/ 60, _minutes(_from) % 60);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    final range = _mode == _RemindMode.range;
    if (range && !_rangeValid) {
      showSnack(context, 'The reminder range has to end after it starts.');
      return;
    }
    if (range && !_everyOk) {
      showSnack(context, 'Enter $minEvery to $maxEvery minutes between reminders.');
      return;
    }
    final startDay = _later ? LogicalDay.format(_day) : null;
    // Checked again here: the form may have stayed open past the reset hour.
    if (startDay != null && startDay.compareTo(_today) <= 0) {
      showSnack(context, 'Pick a day after today, or turn off Schedule for later.');
      return;
    }
    if (startDay != null && _mode == _RemindMode.once && !_repeat && _remindAt != null) {
      final dayStarts = LogicalDay.startOf(startDay, context.read<AppController>().settings.dayResetHour);
      if (_remindAt!.isBefore(dayStarts)) {
        showSnack(context, "The reminder is before the task's day. Pick a later one.");
        return;
      }
    }
    Navigator.of(context).pop();
    await switch (_mode) {
      _RemindMode.off => widget.onSubmit(t, _repeat, _top, null, null, startDay),
      _RemindMode.once => widget.onSubmit(t, _repeat, _top, _remindAt, null, startDay),
      _RemindMode.range => widget.onSubmit(t, _repeat, _top, _rangeStart, TaskRepeat(_every, _until), startDay),
    };
  }

  /// "Schedule for later" date: tomorrow to a year ahead (today and earlier can't be picked).
  Future<void> _pickDay() async {
    final first = _tomorrow;
    final picked = await showDatePicker(
      context: context,
      initialDate: _day.isBefore(first) ? first : _day,
      firstDate: first,
      lastDate: first.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) setState(() => _day = picked);
  }

  Future<String?> _pickTime(String current) async {
    final p = current.split(':');
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1])));
    return t == null ? null : '${twoDigits(t.hour)}:${twoDigits(t.minute)}';
  }

  Future<void> _pickReminder() async {
    final at = await pickTaskReminder(context, initial: _remindAt, daily: _repeat, from: _later ? _day : null);
    if (at != null && mounted) setState(() => _remindAt = at);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final past = _remindAt != null && !_repeat && _remindAt!.isBefore(DateTime.now());
    final onceText = _remindAt == null
        ? 'Pick a time'
        : past
            ? '${formatReminder(_remindAt!, daily: false)} (passed)'
            : formatReminder(_remindAt!, daily: _repeat);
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
              value: _later,
              onChanged: (v) => setState(() {
                _later = v;
                if (v) _top = false; // stars are for today's list
              }),
              title: const Text('Schedule for later'),
              subtitle: Text(
                !_later
                    ? "Off: it shows in today's list"
                    : _repeat
                        ? 'Waits under Scheduled, then shows every day from then'
                        : 'Waits under Scheduled until that day',
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _later
                  ? TimeTile(
                      label: _repeat ? 'Starts' : 'On',
                      value: formatDayKey(LogicalDay.format(_day), _today),
                      onTap: _pickDay,
                    )
                  : const SizedBox(width: double.infinity),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _top,
              onChanged: _later ? null : (v) => setState(() => _top = v),
              title: const Text('In my top 3'),
              subtitle: Text(_later ? 'You can star it on its day' : 'Shown on Today and on the pause screen'),
            ),
            const SizedBox(height: 12),
            // ---- reminder: same Off / Once / Repeat as habits
            Text('Reminder', style: context.type.titleMedium),
            const SizedBox(height: 8),
            SegmentedButton<_RemindMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: _RemindMode.off, label: Text('Off')),
                ButtonSegment(value: _RemindMode.once, label: Text('Once')),
                ButtonSegment(value: _RemindMode.range, label: Text('Repeat')),
              ],
              selected: {_mode},
              onSelectionChanged: (s) {
                setState(() => _mode = s.first);
                if (_mode == _RemindMode.once && _remindAt == null) _pickReminder();
              },
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: switch (_mode) {
                _RemindMode.off => const SizedBox(width: double.infinity),
                _RemindMode.once => TimeTile(label: 'At', value: onceText, onTap: _pickReminder),
                _RemindMode.range => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TimeTile(
                              label: 'From',
                              value: formatClock(_from),
                              onTap: () async {
                                final v = await _pickTime(_from);
                                if (v != null && mounted) setState(() => _from = v);
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TimeTile(
                              label: 'To',
                              value: formatClock(_until),
                              onTap: () async {
                                final v = await _pickTime(_until);
                                if (v != null && mounted) setState(() => _until = v);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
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
                            ? '$_slots reminders a day until you tick it off.'
                            : 'The range has to end after it starts.',
                        style: context.type.bodySmall?.copyWith(color: _rangeValid ? null : c.bad),
                      ),
                    ],
                  ),
              },
            ),
            const SizedBox(height: 16),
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
