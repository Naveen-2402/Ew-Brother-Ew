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

/// Pause a habit, two ways: "Until I resume" (from today, tomorrow or a picked day) or "Dates"
/// (from and to, both included). Paused days count like rest days: not due, no reminder, and
/// the streak neither breaks nor grows. No grace days: a missed day that isn't paused still
/// breaks the streak. The habit's open pause (on now or still to come) is edited here: days
/// already paused are locked; one that hasn't started can be cancelled. [streak]: shown as
/// "Streak stays at N".
Future<void> showPauseSheet(BuildContext context, Habit habit, {int? streak}) {
  final repo = context.read<HabitsRepository>();
  final today = context.read<AppController>().today;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _PauseSheet(repo: repo, habit: habit, today: today, streak: streak),
  );
}

/// A pause that is on now: due again from today or from tomorrow. True if resumed.
Future<bool> showResumeDialog(BuildContext context, Habit habit, HabitPause pause) async {
  final repo = context.read<HabitsRepository>();
  final today = context.read<AppController>().today;
  final day = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('Resume ${habit.name}?'),
      content: const Text('From that day it counts again, and missing it breaks the streak.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
        // A pause ending today already makes it due tomorrow.
        if (pause.to != today)
          TextButton(onPressed: () => Navigator.pop(d, LogicalDay.minusDays(today, -1)), child: const Text('Tomorrow')),
        FilledButton(onPressed: () => Navigator.pop(d, today), child: const Text('Today')),
      ],
    ),
  );
  if (day == null) return false;
  await repo.resume(pause, day);
  return true;
}

class _PauseSheet extends StatefulWidget {
  const _PauseSheet({required this.repo, required this.habit, required this.today, required this.streak});

  final HabitsRepository repo;
  final Habit habit;
  final String today;
  final int? streak;

  @override
  State<_PauseSheet> createState() => _PauseSheetState();
}

class _PauseSheetState extends State<_PauseSheet> {
  late final HabitPause? _open = widget.habit.openPause(widget.today);

  /// On now: its first day is in the past or today, and can't move.
  late final bool _started = (_open?.from.compareTo(widget.today) ?? 1) <= 0;
  late bool _dates = _open?.to != null;
  late String _from = _open?.from ?? widget.today;
  late String _to = _open?.to ?? _plus(_minTo, 6);

  String get _today => widget.today;
  String get _tomorrow => _plus(_today, 1);

  /// The date pickers go up to a year ahead.
  String get _last => _plus(_today, 365);

  static String _plus(String day, int n) => LogicalDay.minusDays(day, -n);

  String _capped(String day) => day.compareTo(_last) > 0 ? _last : day;

  /// The earliest last day: the first day, and never before today.
  String get _minTo => _from.compareTo(_today) > 0 ? _from : _today;

  Future<String?> _pickDay(String initial, String first) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: LogicalDay.parse(_capped(initial.compareTo(first) < 0 ? first : initial)),
      firstDate: LogicalDay.parse(first),
      lastDate: LogicalDay.parse(_last),
    );
    return picked == null ? null : LogicalDay.format(picked);
  }

  /// A new first day; the last day moves with it, so the length stays.
  void _setFrom(String day) => setState(() {
        _to = _capped(_plus(_to, daysBetween(_from, day)));
        _from = day;
      });

  /// "3 days", "1 week", "2 weeks": from the first day, or from today for a pause already on.
  void _length(int days) => setState(() => _to = _capped(_plus(_started ? _today : _from, days - 1)));

  Future<void> _save() async {
    final to = _dates ? _to : null;
    if (!_started && _from.compareTo(_today) < 0) {
      showSnack(context, 'A pause starts today or later.');
      return;
    }
    if (to != null && to.compareTo(_minTo) < 0) {
      showSnack(context, 'The last day has to be on or after the first, and not in the past.');
      return;
    }
    Navigator.of(context).pop();
    await widget.repo.savePause(widget.habit.id, id: _open?.id, from: _from, to: to);
  }

  Future<void> _cancel() async {
    Navigator.of(context).pop();
    await widget.repo.resume(_open!, _today); // hasn't started: dropped
  }

  String get _summary {
    final s = widget.streak;
    final keep = s != null && s > 0 ? ' Streak stays at $s.' : '';
    if (!_dates) {
      final start = _from.compareTo(_today) <= 0
          ? (_started && _from != _today ? 'since ${formatDayKey(_from, _today, inline: true)}' : 'from today')
          : 'from ${formatDayKey(_from, _today, inline: true)}';
      return 'Paused $start until you resume.$keep';
    }
    final n = daysBetween(_from, _to) + 1;
    return 'Paused ${formatDayRange(_from, _to)} · $n ${n == 1 ? 'day' : 'days'}.$keep';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final lengthChips = [(3, '3 days'), (7, '1 week'), (14, '2 weeks')];
    final picked = _from != _today && _from != _tomorrow;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _started ? 'Paused: ${widget.habit.name}' : 'Pause ${widget.habit.name}',
              style: context.type.headlineSmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text('For a trip, sickness or a planned break. Paused days are like rest days.',
                style: context.type.bodySmall),
            const SizedBox(height: 16),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: false, label: Text('Until I resume'), icon: Icon(Icons.pause_rounded)),
                ButtonSegment(value: true, label: Text('Dates'), icon: Icon(Icons.date_range_rounded)),
              ],
              selected: {_dates},
              onSelectionChanged: (s) => setState(() => _dates = s.first),
            ),
            const SizedBox(height: 8),
            if (_started)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  children: [
                    Icon(Icons.lock_outline_rounded, size: 16, color: c.muted),
                    const SizedBox(width: 6),
                    Text('Paused since ${formatDayKey(_from, _today, inline: true)}', style: context.type.bodyMedium),
                  ],
                ),
              )
            else if (!_dates)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Today'),
                      selected: _from == _today,
                      onSelected: (_) => _setFrom(_today),
                    ),
                    ChoiceChip(
                      label: const Text('Tomorrow'),
                      selected: _from == _tomorrow,
                      onSelected: (_) => _setFrom(_tomorrow),
                    ),
                    ChoiceChip(
                      avatar: const Icon(Icons.event_outlined, size: 18),
                      label: Text(picked ? formatDayKey(_from, _today) : 'Pick a day'),
                      selected: picked,
                      onSelected: (_) async {
                        final d = await _pickDay(_from, _today);
                        if (d != null && mounted) _setFrom(d);
                      },
                    ),
                  ],
                ),
              )
            else
              TimeTile(
                label: 'From',
                value: formatDayKey(_from, _today),
                onTap: () async {
                  final d = await _pickDay(_from, _today);
                  if (d != null && mounted) _setFrom(d);
                },
              ),
            if (_dates) ...[
              TimeTile(
                label: 'To (included)',
                value: formatDayKey(_to, _today),
                onTap: () async {
                  final d = await _pickDay(_to, _minTo);
                  if (d != null && mounted) setState(() => _to = d);
                },
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  for (final (n, label) in lengthChips)
                    ActionChip(label: Text(label), onPressed: () => _length(n)),
                ],
              ),
            ],
            const SizedBox(height: 14),
            Text(_summary, style: context.type.bodyMedium?.copyWith(color: c.text)),
            const SizedBox(height: 16),
            Row(
              children: [
                if (_open != null && !_started)
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: c.bad),
                    onPressed: _cancel,
                    child: const Text('Cancel pause'),
                  ),
                if (_started)
                  TextButton(
                    onPressed: () async {
                      final resumed = await showResumeDialog(context, widget.habit, _open!);
                      if (resumed && context.mounted) Navigator.of(context).pop();
                    },
                    child: const Text('Resume'),
                  ),
                const Spacer(),
                FilledButton(onPressed: _save, child: Text(_open == null ? 'Pause' : 'Save')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
