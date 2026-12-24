import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../play/game_scene.dart';
import '../today/sky_scene.dart';
import 'garden_scene.dart';
import 'habit_detail.dart';
import 'habit_editor.dart';
import 'habits_view_model.dart';
import 'pause_sheet.dart';

/// One garden (garden_scene.dart): the sky and the fence, then a strip of lawn per habit with its
/// plant on the left. One tap on a strip ticks today, a tap on the plant opens the history,
/// a long press edits (and pauses). A paused habit is faded with Resume.
class HabitsScreen extends StatelessWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context) => _Garden(
        vm: context.watch<HabitsViewModel>(),
        tipSeen: context.select<AppController, bool>((a) => a.settings.tipWhySeen),
      );
}

class _Garden extends StatefulWidget {
  const _Garden({required this.vm, required this.tipSeen});

  final HabitsViewModel vm;
  final bool tipSeen;

  @override
  State<_Garden> createState() => _GardenState();
}

class _GardenState extends State<_Garden> with GameLoop<_Garden> {
  static final _day = buildTheme(Brightness.light, colors: dayLawn);
  static final _night = buildTheme(Brightness.dark, colors: nightLawn);

  final _stage = GardenStage();
  final _light = ValueNotifier<SkyLight>(SkyLight.now());

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Off while another tab or page is open.
    if (TickerMode.valuesOf(context).enabled) {
      _grow();
    } else {
      rest();
    }
  }

  @override
  void didUpdateWidget(_Garden old) {
    super.didUpdateWidget(old);
    _grow();
  }

  /// To the newest streaks and ticks. The stage knows them at once, the moving starts after this
  /// frame: with animations off it ends right away, and nothing may change during a build.
  void _grow() {
    _stage.set(widget.vm.habits, widget.vm.app.today);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && TickerMode.valuesOf(context).enabled) wake();
    });
  }

  @override
  bool step(double dt) {
    _light.value = SkyLight.now();
    return _stage.step(dt);
  }

  @override
  void dispose() {
    _stage.dispose();
    _light.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<SkyLight>(
        valueListenable: _light,
        // The page's own context for sheets and dialogs: they keep the app's colours.
        builder: (_, light, _) => _page(context, light),
      );

  Widget _page(BuildContext page, SkyLight light) {
    final vm = widget.vm;
    final habits = vm.habits;
    final today = vm.app.today;
    final bright = brightLawn(light);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (bright ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light).copyWith(statusBarColor: Colors.transparent),
      child: Theme(
        data: bright ? _day : _night,
        child: ScenePage(
          ground: CustomPaint(painter: LawnPainter(light: light, index: habits.isEmpty ? 0 : habits.length + 1)),
          scene: GardenSky(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 8, 4),
              child: Row(
                children: [
                  Expanded(child: Text('Habits', style: skyText(28, 720, height: 1.1))),
                  TextButton.icon(
                    style: TextButton.styleFrom(backgroundColor: const Color(0x66130E22)), // dark glass on the sky
                    onPressed: () => showHabitEditor(page),
                    icon: const Icon(Icons.add_rounded, size: 20),
                    label: const Text('New'),
                  ),
                ],
              ),
            ),
          ),
          children: [
            _Lawn(
              light: light,
              index: 0,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (vm.loaded && vm.dueToday > 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                      child: _DayTally(done: vm.doneToday, total: vm.dueToday),
                    ),
                  if (vm.loaded && !widget.tipSeen && habits.any((s) => s.habit.why == null))
                    _WhyTip(onDone: () => vm.app.remember({SettingsKeys.tipWhySeen: '1'})),
                  if (vm.loaded && habits.isEmpty) const _EmptyGarden(),
                ],
              ),
            ),
            for (final (i, h) in habits.indexed)
              // The plants are in the stage: they were put there with the same habits.
              _HabitStrip(
                key: ValueKey('habit-${h.habit.id}'),
                status: h,
                index: i + 1,
                today: today,
                week: vm.week,
                light: light,
                plant: PlantPainter(
                  plant: _stage.plants[i],
                  index: i,
                  light: _light,
                  time: () => time,
                  repaint: Listenable.merge([frame, _light]),
                ),
                onTap: () => vm.toggle(h),
                onMinus: () => vm.decrement(h),
                onDetail: () => showHabitDetail(page, h, today),
                onEdit: () => showHabitEditor(page, habit: h.habit, streak: h.streak),
                onResume: (pause) => showResumeDialog(page, h.habit, pause),
              ),
            if (vm.loaded && habits.isNotEmpty) _Hint(light: light, index: habits.length + 1),
          ],
        ),
      ),
    );
  }
}

/// A strip of lawn under [child].
class _Lawn extends StatelessWidget {
  const _Lawn({required this.light, required this.index, this.tag, required this.child});

  final SkyLight light;
  final int index;
  final (IconData, int)? tag;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(child: CustomPaint(painter: LawnPainter(light: light, index: index, tag: tag))),
          ),
          child,
        ],
      );
}

class _Hint extends StatelessWidget {
  const _Hint({required this.light, required this.index});

  final SkyLight light;
  final int index;

  @override
  Widget build(BuildContext context) => _Lawn(
        light: light,
        index: index,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
          child: Text(
            'Tap to tick today (or add one). Tap the plant for history. Long-press to edit or pause.',
            style: context.type.bodySmall,
          ),
        ),
      );
}

class _EmptyGarden extends StatelessWidget {
  const _EmptyGarden();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
        child: Text(
          'No habits yet. Start with one small one: every habit grows a plant here.',
          style: context.type.bodyLarge,
        ),
      );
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
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(18)),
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

/// One habit: its plant on the left (tap: history), what there is to know, and today's tick.
class _HabitStrip extends StatelessWidget {
  const _HabitStrip({
    super.key,
    required this.status,
    required this.index,
    required this.today,
    required this.week,
    required this.light,
    required this.plant,
    required this.onTap,
    required this.onMinus,
    required this.onDetail,
    required this.onEdit,
    required this.onResume,
  });

  final HabitStatus status;

  /// Strips counted from the fence.
  final int index;
  final String today;
  final List<String> week;
  final SkyLight light;
  final CustomPainter plant;
  final VoidCallback onTap;
  final VoidCallback onMinus;
  final VoidCallback onDetail;
  final VoidCallback onEdit;
  final void Function(HabitPause pause) onResume;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final done = status.doneToday;
    final h = status.habit;
    // Rest day or paused: faded and can't be ticked; long-press and the plant still work.
    final resting = !status.dueToday;
    final pause = h.pausedOn(today);
    final coming = pause == null ? h.openPause(today) : null; // starts on a later day

    return LayoutBuilder(
      builder: (context, box) {
        final spot = PlantSpot(box.maxWidth);
        return _Lawn(
          light: light,
          index: index,
          tag: (habitIcon(h.icon), status.streak),
          child: Stack(
            children: [
              Positioned.fill(child: ExcludeSemantics(child: RepaintBoundary(child: CustomPaint(painter: plant)))),
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: resting ? null : onTap,
                  onLongPress: onEdit,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: spot.height, minWidth: box.maxWidth),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(spot.wide + 4, 18, 8, 12),
                      child: FadeSlideIn(index: index, child: _words(context, c, done, resting, pause, coming)),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: spot.wide,
                child: Semantics(
                  container: true,
                  button: true,
                  label: '${status.streak} day streak${pause != null ? ', paused' : ''}, '
                      'best ${status.bestStreak}. Show history.',
                  child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onDetail, onLongPress: onEdit),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _words(BuildContext context, EwColors c, bool done, bool resting, HabitPause? pause, HabitPause? coming) {
    final h = status.habit;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
                _PausedLine(pause: pause, today: today, onResume: () => onResume(pause))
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
        SizedBox(
          width: 58,
          child: Column(
            children: [
              Opacity(opacity: resting ? 0.45 : 1, child: _TickBox(habit: h, done: done, count: status.count)),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('best ${status.bestStreak}', style: context.type.labelSmall),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// "Paused till Thu 18 Dec" (or "until you resume") with Resume.
class _PausedLine extends StatelessWidget {
  const _PausedLine({required this.pause, required this.today, required this.onResume});

  final HabitPause pause;
  final String today;
  final VoidCallback onResume;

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
          onPressed: onResume,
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
            color: c.surface.withValues(alpha: 0.5),
            border: Border.all(color: done ? c.good : c.muted, width: 1.5),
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
        Flexible(
          child: Text.rich(
            TextSpan(
              text: '$count',
              style: ewText(14, 740, color: count >= target ? c.good : c.text),
              children: [TextSpan(text: ' of $target today', style: context.type.bodySmall)],
            ),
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
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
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
      ),
    );
  }
}
