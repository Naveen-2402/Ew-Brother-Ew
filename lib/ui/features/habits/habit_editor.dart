import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../data/repositories.dart';
import '../../../domain/models.dart';
import '../../app_controller.dart';
import '../../core/habit_icons.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/every_picker.dart';
import '../today/sky_scene.dart';
import 'garden_scene.dart';
import 'pause_sheet.dart';

/// Create or edit a habit: name, icon, its plant in the garden, days of the week, times per day, reminders (off, once,
/// or repeating every N minutes within a time range). Editing also offers Pause and Delete.
/// [streak]: the habit's streak, for the pause sheet's "Streak stays at N".
Future<void> showHabitEditor(BuildContext context, {Habit? habit, int? streak}) {
  final repo = context.read<HabitsRepository>();
  final app = context.read<AppController>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _HabitForm(repo: repo, app: app, habit: habit, streak: streak, outer: context),
  );
}

enum _RemindMode { off, once, range }

class _HabitForm extends StatefulWidget {
  const _HabitForm({
    required this.repo,
    required this.app,
    required this.habit,
    required this.streak,
    required this.outer,
  });

  final HabitsRepository repo;
  final AppController app;
  final Habit? habit;
  final int? streak;
  final BuildContext outer;

  @override
  State<_HabitForm> createState() => _HabitFormState();
}

class _HabitFormState extends State<_HabitForm> with SingleTickerProviderStateMixin {
  late final _name = TextEditingController(text: widget.habit?.name ?? '');
  late final _why = TextEditingController(text: widget.habit?.why ?? '');

  /// A different example each time the form opens.
  static const _whyExamples = [
    'So I sleep better',
    'For a clear head in the morning',
    'To keep up with my kids',
    'So my back stops hurting',
    'To feel proud at night',
    'Because future me will thank me',
  ];
  late final String _whyHint = _whyExamples[DateTime.now().millisecondsSinceEpoch % _whyExamples.length];
  late String _icon = widget.habit?.icon ?? 'spark';

  /// null: one of them at random.
  late PlantForm? _plant = widget.habit?.plant;
  late int _days = widget.habit?.days ?? Habit.everyDay;
  bool _daysError = false; // saved with no day picked: chips outlined red
  late final _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late int _target = widget.habit?.target ?? 1;
  late _RemindMode _mode = switch (widget.habit) {
    null => _RemindMode.off,
    Habit h when h.interval => _RemindMode.range,
    Habit h when h.reminderTime != null => _RemindMode.once,
    _ => _RemindMode.off,
  };
  late String _at = widget.habit?.reminderTime ?? '20:00';
  late String _from = widget.habit?.reminderTime ?? '09:00';
  late String _until = widget.habit?.remindUntil ?? '21:00';
  late int _every = (widget.habit?.remindEvery ?? 0) > 0 ? widget.habit!.remindEvery : 60;
  bool _everyOk = true; // false while a typed Custom value is out of range

  @override
  void dispose() {
    _name.dispose();
    _why.dispose();
    _shake.dispose();
    super.dispose();
  }

  int _minutes(String hhmm) {
    final p = hhmm.split(':');
    return int.parse(p[0]) * 60 + int.parse(p[1]);
  }

  bool get _rangeValid => _minutes(_until) > _minutes(_from);

  /// How many reminders the range gives (shown under the range so the setup is obvious).
  int get _slots => _rangeValid ? (_minutes(_until) - _minutes(_from)) ~/ _every + 1 : 0;

  Future<String?> _pick(String current) async {
    final p = current.split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1])),
    );
    return t == null ? null : '${twoDigits(t.hour)}:${twoDigits(t.minute)}';
  }

  HabitPlan get _plan => switch (_mode) {
        _RemindMode.off => HabitPlan(target: _target, days: _days, why: _why.text, plant: _plant),
        _RemindMode.once => HabitPlan(target: _target, reminder: _at, days: _days, why: _why.text, plant: _plant),
        _RemindMode.range => HabitPlan(
            target: _target,
            reminder: _from,
            every: _every,
            until: _until,
            days: _days,
            why: _why.text,
            plant: _plant,
          ),
      };

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    if (_days == 0) {
      setState(() => _daysError = true);
      _shake.forward(from: 0);
      return;
    }
    if (_mode == _RemindMode.range && !_rangeValid) {
      showSnack(context, 'The reminder range has to end after it starts.');
      return;
    }
    if (_mode == _RemindMode.range && !_everyOk) {
      showSnack(context, 'Enter $minEvery to $maxEvery minutes between reminders.');
      return;
    }
    Navigator.of(context).pop();
    final h = widget.habit;
    if (h == null) {
      await widget.repo.add(name, _icon, _plan);
    } else {
      await widget.repo.update(h.id, name, _icon, _plan, today: widget.app.today);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + inset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.habit == null ? 'New habit' : 'Edit habit', style: context.type.headlineSmall),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              autofocus: widget.habit == null,
              textCapitalization: TextCapitalization.sentences,
              maxLength: maxTitleLength,
              decoration: const InputDecoration(hintText: 'Drink water, walk, read 10 pages', counterText: ''),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _why,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 80,
              decoration: InputDecoration(
                labelText: 'Why it matters to you',
                hintText: _whyHint,
                prefixIcon: const Icon(Icons.favorite_border_rounded),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final e in habitIcons.entries)
                  InkResponse(
                    onTap: () => setState(() => _icon = e.key),
                    radius: 26,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: _icon == e.key ? c.good : c.surfaceHigh,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(e.value, color: _icon == e.key ? c.onAccent : c.text, size: 22),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            // ---- what it grows as in the garden
            Text('Plant', style: context.type.titleMedium),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final (form, label) in const [
                  (null, 'Random'),
                  (PlantForm.flower, 'Flower'),
                  (PlantForm.tree, 'Tree'),
                  (PlantForm.pineapple, 'Pineapple'),
                ]) ...[
                  if (form != null) const SizedBox(width: 8),
                  Expanded(
                    child: _PlantTile(
                      form: form,
                      label: label,
                      id: widget.habit?.id ?? 0,
                      on: _plant == form,
                      onTap: () => setState(() => _plant = form),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Text('It grows with every tick, and bigger with your streak.', style: context.type.bodySmall),
            const SizedBox(height: 20),
            // ---- days of the week, Sunday first
            Text('Days', style: context.type.titleMedium),
            const SizedBox(height: 8),
            AnimatedBuilder(
              animation: _shake,
              builder: (_, child) => Transform.translate(
                offset: Offset(math.sin(_shake.value * math.pi * 6) * 10 * (1 - _shake.value), 0),
                child: child,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < 7; i++)
                    _DayChip(
                      letter: 'SMTWTFS'[i],
                      name: weekdayLong[(i + 6) % 7],
                      on: (_days & (1 << i)) != 0,
                      error: _daysError,
                      onTap: () => setState(() {
                        _days ^= 1 << i;
                        _daysError = false;
                      }),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _days == 0
                  ? 'Pick at least one day'
                  : _days == Habit.everyDay
                      ? 'Every day.'
                      : '${formatWeekdays(_days)}. Other days it rests: hidden, no reminders, streak kept.',
              style: context.type.bodySmall?.copyWith(color: _daysError ? c.bad : null),
            ),
            const SizedBox(height: 20),
            // ---- times per day
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Times a day', style: context.type.titleMedium),
                      Text(
                        _target == 1
                            ? 'Once: one tap ticks it.'
                            : 'Each tap adds one. Done at $_target, whenever you do them.',
                        style: context.type.bodySmall,
                      ),
                    ],
                  ),
                ),
                _Stepper(
                  value: _target,
                  min: 1,
                  max: 30,
                  onChanged: (v) => setState(() => _target = v),
                ),
              ],
            ),
            const SizedBox(height: 20),
            // ---- reminders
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
              onSelectionChanged: (s) => setState(() => _mode = s.first),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: switch (_mode) {
                _RemindMode.off => const SizedBox(width: double.infinity),
                _RemindMode.once => TimeTile(
                    label: 'At',
                    value: formatClock(_at),
                    onTap: () async {
                      final v = await _pick(_at);
                      if (v != null) setState(() => _at = v);
                    },
                  ),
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
                                final v = await _pick(_from);
                                if (v != null) setState(() => _from = v);
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TimeTile(
                              label: 'To',
                              value: formatClock(_until),
                              onTap: () async {
                                final v = await _pick(_until);
                                if (v != null) setState(() => _until = v);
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
                            ? '$_slots reminders a day. Skipped when you\'re on track, '
                                'and they stop once it\'s done.'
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
                if (widget.habit != null)
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: c.bad),
                    onPressed: () async {
                      final outer = widget.outer;
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (d) => AlertDialog(
                          title: const Text('Delete this habit?'),
                          content: const Text('Its streak and history go too.'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Keep')),
                            TextButton(
                              style: TextButton.styleFrom(foregroundColor: c.bad),
                              onPressed: () => Navigator.pop(d, true),
                              child: const Text('Delete'),
                            ),
                          ],
                        ),
                      );
                      if (ok != true || !context.mounted) return;
                      Navigator.of(context).pop();
                      await widget.repo.delete(widget.habit!.id);
                      if (outer.mounted) showSnack(outer, 'Habit deleted');
                    },
                    child: const Text('Delete'),
                  ),
                if (widget.habit != null)
                  TextButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      if (widget.outer.mounted) showPauseSheet(widget.outer, widget.habit!, streak: widget.streak);
                    },
                    child: Text(widget.habit!.openPause(widget.app.today) == null ? 'Pause' : 'Edit pause'),
                  ),
                const Spacer(),
                FilledButton(onPressed: _save, child: Text(widget.habit == null ? 'Add habit' : 'Save')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// One of the plants to choose from, as it looks when it's done for the day. No [form]: random.
class _PlantTile extends StatefulWidget {
  const _PlantTile({required this.form, required this.label, required this.id, required this.on, required this.onTap});

  final PlantForm? form;
  final String label;
  final int id;
  final bool on;
  final VoidCallback onTap;

  @override
  State<_PlantTile> createState() => _PlantTileState();
}

class _PlantTileState extends State<_PlantTile> {
  late final _plant = Plant(widget.id, widget.form ?? PlantForm.flower)..show(8, 1);
  final _noon = ValueNotifier<SkyLight>(SkyLight(12));

  @override
  void dispose() {
    _plant.dispose();
    _noon.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Semantics(
      button: true,
      selected: widget.on,
      label: '${widget.label} plant',
      excludeSemantics: true,
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          decoration: BoxDecoration(
            color: c.surfaceHigh,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: widget.on ? c.good : Colors.transparent, width: 2),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 60,
                width: double.infinity,
                child: widget.form == null
                    ? Icon(Icons.shuffle_rounded, size: 28, color: widget.on ? c.good : c.muted)
                    : RepaintBoundary(child: CustomPaint(painter: _PlantTilePainter(_plant, _noon))),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(widget.label, style: ewText(12.5, widget.on ? 680 : 540, color: c.text)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlantTilePainter extends CustomPainter {
  _PlantTilePainter(this.plant, this.light);

  final Plant plant;
  final ValueNotifier<SkyLight> light;

  late final _painter = PlantPainter(plant: plant, index: 0, light: light, time: () => 0, repaint: light);

  @override
  void paint(Canvas canvas, Size size) => _painter.paintAt(canvas, Offset(size.width / 2, size.height - 2), 0.66);

  @override
  bool shouldRepaint(_PlantTilePainter old) => old.plant != plant;
}

/// One weekday: a round letter, filled when picked, outlined red after saving with none.
class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.letter,
    required this.name,
    required this.on,
    required this.error,
    required this.onTap,
  });

  final String letter;
  final String name;
  final bool on;
  final bool error;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Semantics(
      button: true,
      selected: on,
      label: name,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? c.good : c.surfaceHigh,
            shape: BoxShape.circle,
            border: Border.all(color: error ? c.bad : Colors.transparent, width: 1.5),
          ),
          child: Text(letter, style: ewText(14, 700, color: on ? c.onAccent : c.text)),
        ),
      ),
    );
  }
}

/// − value + with 48 dp targets.
class _Stepper extends StatelessWidget {
  const _Stepper({required this.value, required this.min, required this.max, required this.onChanged});

  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Container(
      decoration: BoxDecoration(color: c.surfaceHigh, borderRadius: BorderRadius.circular(16)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Fewer',
            onPressed: value > min ? () => onChanged(value - 1) : null,
            icon: const Icon(Icons.remove_rounded),
          ),
          SizedBox(
            width: 28,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: ewText(18, 760, width: 82, color: c.text),
            ),
          ),
          IconButton(
            tooltip: 'More',
            onPressed: value < max ? () => onChanged(value + 1) : null,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
    );
  }
}
