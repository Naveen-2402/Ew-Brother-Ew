import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
      onSubmit: (f) async {
        final starred = await repo.add(
          f.title,
          repeatDaily: f.repeat,
          top: f.top,
          remindAt: f.remindAt,
          repeat: f.again,
          startDay: f.startDay,
          description: f.description,
          link: f.link,
        );
        if (!starred && context.mounted) showSnack(context, 'Only 3 can be starred. Added without a star.');
      },
    ),
  );
}

/// Edit title, description, link, repeat, schedule, star and reminder; delete.
Future<void> showTaskEditor(BuildContext context, Task task) {
  final repo = context.read<TasksRepository>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _TaskForm(
      title: 'Edit task',
      submitLabel: 'Save',
      initial: task,
      onSubmit: (f) async {
        await repo.edit(
          task.id,
          title: f.title,
          repeatDaily: f.repeat,
          remindAt: f.remindAt,
          repeat: f.again,
          startDay: f.startDay,
          description: f.description,
          link: f.link,
        );
        if (f.top != task.isTop3) {
          final ok = await repo.setTop(task.id, f.top);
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

/// What the form saves. [startDay]: "Schedule for later" day key, or null to show it now.
/// [description] and [link]: as typed; the repository trims them and stores empty as none.
typedef _TaskFields = ({
  String title,
  bool repeat,
  bool top,
  DateTime? remindAt,
  TaskRepeat? again,
  String? startDay,
  String? description,
  String? link,
});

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
  final Future<void> Function(_TaskFields fields) onSubmit;
  final Future<void> Function()? onDelete;

  @override
  State<_TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends State<_TaskForm> {
  static const _maxNotes = 500;
  static const _maxLink = 2000;

  late final _text = TextEditingController(text: widget.initial?.title ?? '');
  // Description and link: hidden behind "+ Description" / "+ Link" until given.
  late final _notes = TextEditingController(text: widget.initial?.description ?? '');
  late final _link = TextEditingController(text: widget.initial?.link ?? '');
  late bool _notesOn = widget.initial?.description != null;
  late bool _linkOn = widget.initial?.link != null;
  final _notesFocus = FocusNode();
  final _linkFocus = FocusNode();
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
    _notes.dispose();
    _link.dispose();
    _notesFocus.dispose();
    _linkFocus.dispose();
    super.dispose();
  }

  /// A chip opened a field: show it, then type into it.
  void _open(VoidCallback show, FocusNode focus) {
    setState(show);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) focus.requestFocus();
    });
  }

  /// Paste button: the first web address in the copied text (shared text often has a title
  /// before it), or all of it.
  Future<void> _pasteLink() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      showSnack(context, 'Nothing copied yet.');
      return;
    }
    // A sentence's full stop or comma right after the address isn't part of it.
    final found = RegExp(r'https?://\S+').firstMatch(text)?.group(0)?.replaceFirst(RegExp(r'[.,;:!?]+$'), '');
    final url = found ?? text;
    _link.text = url;
    _link.selection = TextSelection.collapsed(offset: url.length);
  }

  Future<void> _submit() async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    var link = _linkOn ? _link.text.trim() : '';
    if (link.contains(RegExp(r'\s'))) {
      showSnack(context, 'A link has no spaces. Check the link.');
      return;
    }
    if (link.isNotEmpty && !link.contains('://')) link = 'https://$link';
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
    final (DateTime? remindAt, TaskRepeat? again) = switch (_mode) {
      _RemindMode.off => (null, null),
      _RemindMode.once => (_remindAt, null),
      _RemindMode.range => (_rangeStart, TaskRepeat(_every, _until)),
    };
    await widget.onSubmit((
      title: t,
      repeat: _repeat,
      top: _top,
      remindAt: remindAt,
      again: again,
      startDay: startDay,
      description: _notesOn ? _notes.text : null,
      link: link,
    ));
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
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_notesOn)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: TextField(
                        controller: _notes,
                        focusNode: _notesFocus,
                        textCapitalization: TextCapitalization.sentences,
                        minLines: 2,
                        maxLines: 5,
                        maxLength: _maxNotes,
                        decoration: InputDecoration(
                          hintText: 'Description',
                          counterText: '',
                          prefixIcon: const Icon(Icons.notes_rounded),
                          suffixIcon: IconButton(
                            tooltip: 'Remove description',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => setState(() {
                              _notesOn = false;
                              _notes.clear();
                            }),
                          ),
                        ),
                      ),
                    ),
                  if (_linkOn)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: TextField(
                        controller: _link,
                        focusNode: _linkFocus,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        maxLength: _maxLink,
                        decoration: InputDecoration(
                          hintText: 'Paste or type a link',
                          counterText: '',
                          prefixIcon: const Icon(Icons.link_rounded),
                          suffixIcon: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Paste',
                                icon: const Icon(Icons.content_paste_rounded),
                                onPressed: _pasteLink,
                              ),
                              IconButton(
                                tooltip: 'Remove link',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () => setState(() {
                                  _linkOn = false;
                                  _link.clear();
                                }),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (!_notesOn || !_linkOn)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(
                        spacing: 8,
                        children: [
                          if (!_notesOn)
                            ActionChip(
                              avatar: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('Description'),
                              onPressed: () => _open(() => _notesOn = true, _notesFocus),
                            ),
                          if (!_linkOn)
                            ActionChip(
                              avatar: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('Link'),
                              onPressed: () => _open(() => _linkOn = true, _linkFocus),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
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
