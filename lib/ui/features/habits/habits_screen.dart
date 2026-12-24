import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../core/logical_day.dart';
import '../../../data/settings_keys.dart';
import '../../../domain/models.dart';
import '../../app_controller.dart';
import '../../core/habit_icons.dart';
import '../../core/theme.dart';
import '../../core/widgets/celebrate.dart';
import '../../core/widgets/common.dart';
import '../focus/scene_tools.dart';
import '../today/sky_scene.dart';
import 'garden_scene.dart';
import 'habit_detail.dart';
import 'habit_editor.dart';
import 'habits_view_model.dart';
import 'pause_sheet.dart';

/// The garden on top (garden_scene.dart), then the list. One tap anywhere on a habit ticks today.
/// Long-press edits (and pauses).
/// Flat ruled rows instead of cards; the 7-day strip reads like a calendar line. Under it, this
/// week's ring and how many times it was ever done. A paused habit is faded with Resume.
class HabitsScreen extends StatelessWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<HabitsViewModel>();
    final tipSeen = context.select<AppController, bool>((a) => a.settings.tipWhySeen);
    final c = context.ew;
    final week = vm.week;

    return ScenePage(
      scene: HabitGarden(
        habits: vm.habits,
        today: vm.app.today,
        page: c.bg,
        onPlant: (h) => showHabitDetail(context, h, vm.app.today),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 8, 4),
          child: Row(
            children: [
              Expanded(child: Text('Habits', style: skyText(28, 720, height: 1.1))),
              TextButton.icon(
                style: TextButton.styleFrom(backgroundColor: const Color(0x66130E22)), // dark glass on the sky
                onPressed: () => showHabitEditor(context),
                icon: const Icon(Icons.add_rounded, size: 20),
                label: const Text('New'),
              ),
            ],
          ),
        ),
      ),
      children: [
        if (vm.loaded && vm.dueToday > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: _DayTally(done: vm.doneToday, total: vm.dueToday),
          ),
        if (vm.loaded && !tipSeen && vm.habits.any((s) => s.habit.why == null))
          _WhyTip(onDone: () => vm.app.remember({SettingsKeys.tipWhySeen: '1'})),
        if (vm.loaded && vm.habits.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
            child: Text(
              'No habits yet. Start with one small one.',
              style: context.type.bodyLarge?.copyWith(color: c.muted),
            ),
          ),
        for (var i = 0; i < vm.habits.length; i++) ...[
          if (i > 0) Divider(indent: 82, endIndent: 20, color: c.surfaceHigh),
          FadeSlideIn(
            key: ValueKey('habit-${vm.habits[i].habit.id}'),
            index: i,
            child: _HabitRow(
              status: vm.habits[i],
              today: vm.app.today,
              week: week,
              onTap: () => vm.toggle(vm.habits[i]),
              onMinus: () => vm.decrement(vm.habits[i]),
              onDetail: () => showHabitDetail(context, vm.habits[i], vm.app.today),
            ),
          ),
        ],
        if (vm.loaded && vm.habits.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Text(
              'Tap to tick today (or add one). Tap the streak for history. Long-press to edit or pause.',
              style: context.type.bodySmall,
            ),
          ),
      ],
    );
  }
}

/// One-time tip for habits made before "why" existed.
class _WhyTip extends StatelessWidget {
  const _WhyTip({required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(color: c.surfaceHigh, borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          Icon(Icons.favorite_border_rounded, color: c.warn),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'New: write why each habit matters to you. It shows on the habit and in its reminder. '
              'Long-press a habit to add it.',
              style: context.type.bodySmall?.copyWith(color: c.text),
            ),
          ),
          TextButton(onPressed: onDone, child: const Text('Got it')),
        ],
      ),
    );
  }
}

/// "3 of 5 today" with a segmented bar, one segment per habit.
class _DayTally extends StatelessWidget {
  const _DayTally({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Row(
      children: [
        Text.rich(
          TextSpan(
            text: '$done',
            style: ewText(18, 760, width: 82, color: done == total ? c.good : c.text),
            children: [TextSpan(text: ' of $total today', style: context.type.bodySmall)],
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Row(
            children: [
              for (var i = 0; i < total; i++) ...[
                if (i > 0) const SizedBox(width: 3),
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 4,
                    decoration: BoxDecoration(
                      color: i < done ? c.good : c.surfaceHigh,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _HabitRow extends StatelessWidget {
  const _HabitRow({
    required this.status,
    required this.today,
    required this.week,
    required this.onTap,
    required this.onMinus,
    required this.onDetail,
  });

  final HabitStatus status;
  final String today;
  final List<String> week;
  final VoidCallback onTap;
  final VoidCallback onMinus;
  final VoidCallback onDetail;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final done = status.doneToday;
    final h = status.habit;
    // Rest day or paused: faded and can't be ticked; long-press and the streak still work.
    final resting = !status.dueToday;
    final pause = h.pausedOn(today);
    final coming = pause == null ? h.openPause(today) : null; // starts on a later day

    return InkWell(
      onTap: resting ? null : onTap,
      onLongPress: () => showHabitEditor(context, habit: h, streak: status.streak),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 8, 14),
        child: Row(
          children: [
            Opacity(opacity: resting ? 0.45 : 1, child: _TickBox(habit: h, done: done, count: status.count)),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    h.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.titleMedium?.copyWith(color: done || resting ? c.muted : c.text),
                  ),
                  if (h.why != null)
                    Text(
                      h.why!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.type.bodySmall?.copyWith(fontStyle: FontStyle.italic, color: c.muted),
                    ),
                  if (pause != null)
                    _PausedLine(habit: h, pause: pause, today: today)
                  else if (resting) ...[
                    const SizedBox(height: 2),
                    Text('Rest day · ${formatWeekdays(h.days)}', style: context.type.bodySmall),
                  ] else if (h.multi) ...[
                    const SizedBox(height: 6),
                    _CountLine(count: status.count, target: h.target, onMinus: onMinus),
                  ],
                  if (coming != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Pauses from ${formatDayKey(coming.from, today, inline: true)}',
                      style: context.type.bodySmall?.copyWith(color: c.warn),
                    ),
                  ],
                  const SizedBox(height: 8),
                  _WeekStrip(week: week, last7: status.last7, due7: status.due7),
                  if (status.weekDue > 0 || status.totalDone > 0) ...[
                    const SizedBox(height: 6),
                    _Progress(status: status),
                  ],
                  if (h.reminderTime != null) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.notifications_none_rounded, size: 14, color: c.muted),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            habitReminderText(h),
                            style: context.type.bodySmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 4),
            _Streak(days: status.streak, best: status.bestStreak, paused: pause != null, onTap: onDetail),
          ],
        ),
      ),
    );
  }
}

/// "Paused till Thu 18 Dec" (or "until you resume") with Resume.
class _PausedLine extends StatelessWidget {
  const _PausedLine({required this.habit, required this.pause, required this.today});

  final Habit habit;
  final HabitPause pause;
  final String today;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final to = pause.to;
    return Row(
      children: [
        Icon(Icons.pause_circle_outline_rounded, size: 16, color: c.warn),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            to == null
                ? 'Paused until you resume'
                : to == today
                    ? 'Paused today'
                    : 'Paused till ${formatDayKey(to, today, inline: true)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.type.bodySmall?.copyWith(color: c.warn),
          ),
        ),
        TextButton(
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          onPressed: () => showResumeDialog(context, habit, pause),
          child: const Text('Resume'),
        ),
      ],
    );
  }
}

/// This week as a small ring (due days done of due days) with what's left, and the lifetime
/// count: "2 more this week · 143 times".
class _Progress extends StatelessWidget {
  const _Progress({required this.status});

  final HabitStatus status;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final s = status;
    final week = s.weekDue == 0
        ? null
        : s.weekLeft > 0
            ? '${s.weekLeft} more this week'
            : s.weekDone >= s.weekDue
                ? 'Week done'
                : '${s.weekDone} of ${s.weekDue} this week';
    final ever = s.totalDone == 0
        ? null
        : s.habit.multi
            ? '${s.totalDone} full ${s.totalDone == 1 ? 'day' : 'days'}'
            : '${s.totalDone} ${s.totalDone == 1 ? 'time' : 'times'}';
    return Row(
      children: [
        if (week != null) ...[
          SizedBox.square(
            dimension: 14,
            child: CircularProgressIndicator(
              value: s.weekDone / s.weekDue,
              strokeWidth: 2.5,
              color: c.good,
              backgroundColor: c.surfaceHigh,
            ),
          ),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            [?week, ?ever].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.type.bodySmall,
          ),
        ),
      ],
    );
  }
}

/// Plain habit: icon, then a filled check. Several a day: the count, filling up from the bottom.
class _TickBox extends StatelessWidget {
  const _TickBox({required this.habit, required this.done, required this.count});

  final Habit habit;
  final bool done;
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final fill = habit.multi ? (count / habit.target).clamp(0.0, 1.0) : (done ? 1.0 : 0.0);
    return TickPop(
      level: habit.multi ? count : (done ? 1 : 0),
      done: done,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: done ? c.good : c.surfaceHigh, width: 1.5),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Align(
                alignment: Alignment.bottomCenter,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: fill),
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) => FractionallySizedBox(
                    heightFactor: v,
                    widthFactor: 1,
                    child: ColoredBox(color: done ? c.good : c.good.withValues(alpha: 0.28)),
                  ),
                ),
              ),
              Center(
                child: done
                    ? DrawnCheck(color: c.onAccent, size: 24)
                    : habit.multi
                        ? Text('$count', style: ewText(18, 780, width: 80, color: c.text))
                        : Icon(habitIcon(habit.icon), color: c.text, size: 22),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "3 of 8 today" with a − to undo a stray tap.
class _CountLine extends StatelessWidget {
  const _CountLine({required this.count, required this.target, required this.onMinus});

  final int count;
  final int target;
  final VoidCallback onMinus;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Row(
      children: [
        Text.rich(
          TextSpan(
            text: '$count',
            style: ewText(14, 740, color: count >= target ? c.good : c.text),
            children: [TextSpan(text: ' of $target today', style: context.type.bodySmall)],
          ),
        ),
        const SizedBox(width: 6),
        if (count > 0)
          SizedBox(
            width: 32,
            height: 28,
            child: IconButton(
              tooltip: 'One less',
              padding: EdgeInsets.zero,
              iconSize: 18,
              onPressed: onMinus,
              icon: Icon(Icons.remove_circle_outline_rounded, color: c.muted),
            ),
          ),
      ],
    );
  }
}

/// Seven short bars, oldest left, today right. Day letters underneath, today in full ink.
/// A rest day that wasn't done is a thin dash instead of an empty bar.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.week, required this.last7, required this.due7});

  final List<String> week;
  final List<bool> last7;
  final List<bool> due7;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 7; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Column(
            children: [
              SizedBox(
                height: 7,
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 20,
                    height: last7[i] || due7[i] ? 7 : 2,
                    decoration: BoxDecoration(
                      color: last7[i] ? c.good : c.surfaceHigh,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                weekdayShort[LogicalDay.parse(week[i]).weekday - 1].substring(0, 1),
                style: ewText(10, i == 6 ? 700 : 500, color: i == 6 ? c.text : c.muted),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Streak with a flame (haldi from 3 days) and the best streak under it ("paused" while
/// paused: the number holds). Tap for history.
class _Streak extends StatelessWidget {
  const _Streak({required this.days, required this.best, required this.paused, required this.onTap});

  final int days;
  final int best;
  final bool paused;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final hot = days >= 3;
    return Semantics(
      button: true,
      label: '$days day streak${paused ? ', paused' : ''}, best $best. Show history.',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.local_fire_department_rounded,
                      size: 16,
                      color: days > 0 ? (hot ? c.warn : c.muted) : c.surfaceHigh,
                    ),
                    const SizedBox(width: 2),
                    RollingNumber(value: days, style: ewText(24, 800, width: 78, height: 1, color: hot ? c.warn : c.text)),
                  ],
                ),
                const SizedBox(height: 2),
                Text(paused ? 'paused' : 'best $best', style: context.type.labelSmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
