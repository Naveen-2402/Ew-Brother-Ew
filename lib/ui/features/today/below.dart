import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../domain/models.dart';
import '../../app.dart';
import '../../core/habit_icons.dart';
import '../../core/theme.dart';
import '../../core/widgets/celebrate.dart';
import '../../core/widgets/common.dart';
import '../focus/scene_tools.dart';
import '../habits/habit_editor.dart';
import '../play/game_scene.dart';
import '../tasks/task_review_sheet.dart';
import '../tasks/task_sheets.dart';
import 'below_lake.dart';
import 'below_lights.dart';
import 'below_wood.dart';
import 'today_alerts.dart';
import 'today_view_model.dart';

/// The lower half of Today: the top 3 tasks, the habits and the alerts in one picture that goes down
/// to the edge of the screen. Under the lake, in a wood with lanterns, or under northern lights;
/// picked in Settings. Always in night colours, whatever the app's theme.
class Below extends StatefulWidget {
  const Below({super.key, required this.vm, required this.look});

  final TodayViewModel vm;
  final HomeLook look;

  @override
  State<Below> createState() => _BelowState();
}

class _BelowState extends State<Below> with GameLoop<Below>, AutomaticKeepAliveClientMixin<Below> {
  static final _themes = {
    HomeLook.lake: _words(const Color(0xFF0E1C42), const Color(0xFFBFD4E6)),
    HomeLook.wood: _words(const Color(0xFF12262E), const Color(0xFFBCD6D2)),
    HomeLook.lights: _words(const Color(0xFF15142E), const Color(0xFFD0C8E0)),
  };

  /// The night colours with a soft shadow under the words.
  static ThemeData _words(Color bg, Color muted) {
    const night = EwColors.dark;
    final theme = buildTheme(
      Brightness.dark,
      colors: EwColors(
        bg: bg,
        surface: const Color(0x8C12102A),
        surfaceHigh: const Color(0x3DDCE8FF),
        text: night.text,
        muted: muted,
        good: night.good,
        warn: night.warn,
        bad: const Color(0xFFFF8A84),
        insta: night.insta,
        shorts: night.shorts,
        onAccent: night.onAccent,
      ),
    );
    TextStyle? soft(TextStyle? s) => s?.copyWith(shadows: const [Shadow(color: Color(0xB304061A), blurRadius: 8)]);
    final t = theme.textTheme;
    return theme.copyWith(
      textTheme: t.copyWith(
        titleLarge: soft(t.titleLarge),
        titleMedium: soft(t.titleMedium),
        bodyLarge: soft(t.bodyLarge),
        bodyMedium: soft(t.bodyMedium),
        bodySmall: soft(t.bodySmall),
        labelLarge: soft(t.labelLarge),
      ),
    );
  }

  ui.FragmentShader? _shader;
  String? _asset;
  ValueNotifier<bool>? _scrolling;

  double _now() => time;

  /// Scrolled away and back it goes on where it was.
  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
    // Off while another tab or page is open.
    if (!TickerMode.valuesOf(context).enabled) {
      rest();
      return;
    }
    _loadLight();
    wake();
  }

  @override
  void didUpdateWidget(Below old) {
    super.didUpdateWidget(old);
    if (!TickerMode.valuesOf(context).enabled) return;
    _loadLight();
    wake(); // something was ticked
  }

  /// Moves again whenever the page is scrolled.
  void _follow() {
    final next = Scrollable.maybeOf(context)?.position.isScrollingNotifier;
    if (next == _scrolling) return;
    _scrolling?.removeListener(_onScroll);
    _scrolling = next?..addListener(_onScroll);
  }

  void _onScroll() {
    if (!still && (_scrolling?.value ?? false) && TickerMode.valuesOf(context).enabled) wake();
  }

  void _loadLight() {
    final asset = switch (widget.look) {
      HomeLook.lake => 'shaders/deep_water.frag',
      HomeLook.lights => 'shaders/northern_lights.frag',
      HomeLook.wood => null,
    };
    if (asset == _asset) return;
    _asset = asset;
    _shader?.dispose();
    _shader = null;
    if (asset == null) return;
    loadShader(asset).then((s) {
      if (!mounted || _asset != asset) {
        s?.dispose();
        return;
      }
      setState(() => _shader = s);
    });
  }

  /// Everything here follows [time].
  @override
  bool step(double dt) => false;

  @override
  void dispose() {
    _scrolling?.removeListener(_onScroll);
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final foot = MediaQuery.paddingOf(context).bottom; // behind the floating bar
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barsOnDark,
      child: Theme(
        data: _themes[widget.look]!,
        child: Stack(
          children: [
            Positioned.fill(
              child: ExcludeSemantics(child: Stack(children: _back(context, foot))),
            ),
            // Its own material: taps show above the picture.
            Material(
              type: MaterialType.transparency,
              child: Padding(
                padding: EdgeInsets.only(bottom: foot),
                // This context for sheets and dialogs: outside the night colours, so they keep the app's.
                child: _Content(vm: widget.vm, look: widget.look, page: context, time: _now, frame: frame),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _back(BuildContext context, double foot) {
    final page = context.ew.bg;
    Widget moving(CustomPainter painter) => Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: painter)));
    // The end of the page is a picture of its own: a longer list doesn't paint it again.
    Widget end(CustomPainter painter, double over) => Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: over + foot,
          child: StillPicture(painter: painter, id: widget.look, color: Colors.transparent),
        );
    return switch (widget.look) {
      HomeLook.lake => [
          moving(WaterPainter(shader: _shader, time: _now, foot: foot, repaint: frame)),
          moving(LakeLifePainter(time: _now, foot: foot, repaint: frame)),
          end(const LakeFloorPainter(), LakeFloorPainter.over),
        ],
      HomeLook.wood => [
          Positioned.fill(
            child: StillPicture(
              painter: WoodPainter(page: page, foot: foot),
              id: (widget.look, page, foot),
              color: const Color(0xFF12202E),
            ),
          ),
          moving(FirefliesPainter(time: _now, foot: foot, repaint: frame)),
        ],
      HomeLook.lights => [
          moving(LightsPainter(shader: _shader, time: _now, foot: foot, repaint: frame)),
          end(const ShorePainter(), ShorePainter.over),
        ],
    };
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.vm, required this.look, required this.page, required this.time, required this.frame});

  final TodayViewModel vm;
  final HomeLook look;
  final BuildContext page;
  final double Function() time;
  final Listenable frame;

  @override
  Widget build(BuildContext context) {
    final wood = look == HomeLook.wood;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: look == HomeLook.lake ? 16 : 10),
        SectionTitle(
          'Top 3 today',
          trailing: TextButton(
            onPressed: () => context.read<TabIndex>().value = 1,
            child: const Text('All tasks'),
          ),
        ),
        if (vm.loaded && vm.top.isEmpty)
          EmptyState(line: 'No tasks yet.', action: 'Add a task', onPressed: () => showQuickAddTask(page)),
        if (wood)
          _Signpost(vm: vm, page: page)
        else ...[
          if (vm.top.isNotEmpty) _tasks(),
          if (vm.oldTasks.isNotEmpty) _ReviewCard(tasks: vm.oldTasks, page: page),
        ],
        SectionTitle(
          'Habits',
          trailing: TextButton(
            onPressed: () => context.read<TabIndex>().value = 2,
            child: const Text('All habits'),
          ),
        ),
        if (vm.loaded && (vm.weekDue > 0 || vm.pausedToday > 0))
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Text(
              [
                if (vm.weekDue > 0) 'This week: ${vm.weekDone} of ${vm.weekDue}',
                if (vm.pausedToday > 0) '${vm.pausedToday} paused',
              ].join(' · '),
              style: context.type.bodySmall,
            ),
          ),
        if (vm.focus != null) _FocusHabit(status: vm.focus!),
        if (vm.loaded && vm.habitCount == 0)
          EmptyState(line: 'No habits yet.', action: 'Add a habit', onPressed: () => showHabitEditor(page))
        else if (vm.loaded && vm.habitList.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Text(
              vm.pausedToday > 0 ? 'No habits due today.' : 'Rest day: no habits due today.',
              style: context.type.bodyMedium,
            ),
          )
        else if (vm.habitList.isNotEmpty)
          _Habits(vm: vm, look: look, time: time, frame: frame),
        TodayAlerts(look: look, page: page, time: time, frame: frame),
      ],
    );
  }

  Widget _tasks() {
    final rows = [
      for (final (i, t) in vm.top.indexed)
        FadeSlideIn(
          key: ValueKey('top-${t.id}'),
          index: i,
          child: _TaskRow(task: t, bubble: look == HomeLook.lake, onTap: () => vm.toggleTask(t)),
        ),
    ];
    if (look == HomeLook.lake) return Column(children: rows);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: CustomPaint(
        painter: const GlassPainter(),
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: rows)),
      ),
    );
  }
}

// ---- Tasks.

/// A task's words, struck out once it's done.
class _TaskWords extends StatelessWidget {
  const _TaskWords({required this.task});

  final Task task;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return AnimatedDefaultTextStyle(
      duration: const Duration(milliseconds: 200),
      style: context.type.bodyLarge!.copyWith(
        color: task.isDone ? c.muted : c.text,
        decoration: task.isDone ? TextDecoration.lineThrough : null,
        decorationColor: c.muted,
      ),
      child: Text(task.title, maxLines: 2, overflow: TextOverflow.ellipsis),
    );
  }
}

/// With a bubble that bursts (golden for a starred task), or the round check and a star.
class _TaskRow extends StatelessWidget {
  const _TaskRow({required this.task, required this.bubble, required this.onTap});

  final Task task;
  final bool bubble;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        checked: task.isDone,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                if (bubble)
                  TickPop(
                    level: task.isDone ? 1 : 0,
                    done: task.isDone,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: task.isDone ? 1 : 0),
                      duration: _moveTime(context, 500),
                      builder: (_, v, _) =>
                          CustomPaint(size: const Size.square(48), painter: BubblePainter(pop: v, gold: task.isTop3)),
                    ),
                  )
                else
                  CheckDot(done: task.isDone, onTap: onTap),
                Expanded(child: _TaskWords(task: task)),
                _TaskMarks(task: task, star: !bubble),
                SizedBox(width: bubble ? 12 : 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Repeats every day, and a star for a starred one.
class _TaskMarks extends StatelessWidget {
  const _TaskMarks({required this.task, required this.star});

  final Task task;
  final bool star;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (task.repeatDaily) Icon(Icons.repeat_rounded, size: 18, color: context.ew.muted),
          if (star && task.isTop3)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Icon(Icons.star_rounded, size: 18, color: context.ew.warn),
            ),
        ],
      );
}

/// "3 tasks waiting a week+" with Review: old tasks get a decision instead of piling up.
String _waiting(List<Task> tasks) => '${tasks.length} ${tasks.length == 1 ? 'task' : 'tasks'} waiting a week+';

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.tasks, required this.page});

  final List<Task> tasks;
  final BuildContext page;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Material(
          color: const Color(0xA64A3222),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0x40FFB547)),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => showTaskReview(page, tasks),
            child: Padding(padding: const EdgeInsets.fromLTRB(16, 12, 8, 12), child: _ReviewWords(tasks: tasks)),
          ),
        ),
      );
}

class _ReviewWords extends StatelessWidget {
  const _ReviewWords({required this.tasks});

  final List<Task> tasks;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Row(
      children: [
        Icon(Icons.hourglass_bottom_rounded, size: 20, color: c.warn),
        const SizedBox(width: 10),
        Expanded(child: Text(_waiting(tasks), style: context.type.bodyMedium)),
        Text('Review', style: context.type.labelLarge?.copyWith(color: c.warn)),
        Icon(Icons.chevron_right_rounded, color: c.warn),
      ],
    );
  }
}

/// In the wood: a sign for each task, and one for the tasks that wait too long.
class _Signpost extends StatelessWidget {
  const _Signpost({required this.vm, required this.page});

  final TodayViewModel vm;
  final BuildContext page;

  @override
  Widget build(BuildContext context) {
    if (vm.top.isEmpty && vm.oldTasks.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 16, 12),
      child: CustomPaint(
        painter: const PostPainter(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, t) in vm.top.indexed)
              FadeSlideIn(
                key: ValueKey('top-${t.id}'),
                index: i,
                child: MergeSemantics(
                  child: Semantics(
                    checked: t.isDone,
                    child: _Sign(
                      wide: const [0.92, 0.84, 0.88][i % 3],
                      wood: t.isTop3 ? const Color(0xFFA8743A) : const Color(0xFF7E5A44),
                      seed: i + 3,
                      onTap: () => vm.toggleTask(t),
                      child: Row(
                        children: [
                          CheckDot(done: t.isDone, onTap: () => vm.toggleTask(t)),
                          Expanded(child: _TaskWords(task: t)),
                          _TaskMarks(task: t, star: true),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (vm.oldTasks.isNotEmpty)
              _Sign(
                wide: 1,
                wood: const Color(0xFF8A4A2C),
                seed: 9,
                onTap: () => showTaskReview(page, vm.oldTasks),
                child: Padding(padding: const EdgeInsets.only(left: 14), child: _ReviewWords(tasks: vm.oldTasks)),
              ),
          ],
        ),
      ),
    );
  }
}

class _Sign extends StatelessWidget {
  const _Sign({required this.wide, required this.wood, required this.seed, required this.onTap, required this.child});

  /// Share of the width.
  final double wide;
  final Color wood;
  final int seed;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: wide,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: CustomPaint(
              painter: SignPainter(wood: wood, seed: seed),
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: onTap,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(padding: const EdgeInsets.only(right: SignPainter.point + 6), child: child),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

// ---- Habits.

/// The habit picked on the Sunday review.
class _FocusHabit extends StatelessWidget {
  const _FocusHabit({required this.status});

  final HabitStatus status;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final s = status;
    final line = s.weekDue == 0
        ? 'Resting this week'
        : s.weekDone >= s.weekDue
            ? 'Week done'
            : '${s.weekDone} of ${s.weekDue} days this week';
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.good.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 36,
            child: CircularProgressIndicator(
              value: s.weekDue == 0 ? 0 : s.weekDone / s.weekDue,
              strokeWidth: 4,
              color: c.good,
              backgroundColor: c.surfaceHigh,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Focus this week', style: context.type.labelMedium?.copyWith(color: c.good)),
                Text(s.habit.name, style: context.type.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(line, style: context.type.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// How full a habit is today, 0 to 1.
double habitFill(HabitStatus s) {
  if (s.doneToday) return 1;
  final target = s.habit.target;
  return s.habit.multi && target > 0 ? (s.count / target).clamp(0.0, 1.0) : 0;
}

class _Habits extends StatelessWidget {
  const _Habits({required this.vm, required this.look, required this.time, required this.frame});

  final TodayViewModel vm;
  final HomeLook look;
  final double Function() time;
  final Listenable frame;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(horizontal: look == HomeLook.wood ? 0 : 12),
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth;
            final text = MediaQuery.textScalerOf(context).scale(100) / 100;
            final list = vm.habitList;
            if (look == HomeLook.wood) return _ropes(w, text, list);
            // Two in a row on a phone, one with large text.
            final across = (w / (160 * math.max(1, text))).floor().clamp(1, 4);
            return Wrap(
              children: [
                for (final (i, s) in list.indexed)
                  SizedBox(
                    width: (w / across).floorToDouble(),
                    child: _Tap(
                      key: ValueKey(s.habit.id),
                      status: s,
                      onTap: () => vm.toggleHabit(s),
                      builder: (lit) => look == HomeLook.lake ? _jelly(i, s, lit) : _glass(i, s, lit),
                    ),
                  ),
              ],
            );
          },
        ),
      );

  Widget _jelly(int i, HabitStatus s, double lit) => Row(
        children: [
          // Moves by itself: the words around it aren't painted again.
          RepaintBoundary(
            child: AnimatedBuilder(
              animation: frame,
              builder: (_, child) => Transform.translate(offset: Offset(0, 3 * math.sin(time() * 0.8 + i * 1.7)), child: child),
              child: CustomPaint(
                painter: JellyPainter(color: jellyColors[i % jellyColors.length], lit: lit, seed: i, time: time, repaint: frame),
                child: SizedBox.fromSize(
                  size: JellyPainter.size,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: EdgeInsets.only(top: JellyPainter.head.dy - 10),
                      child: Icon(
                        habitIcon(s.habit.icon),
                        size: 20,
                        color: lit > 0.6 ? const Color(0xDB101430) : const Color(0xEBF0FAFF),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(child: _HabitWords(status: s)),
        ],
      );

  Widget _glass(int i, HabitStatus s, double lit) {
    final color = glassColors[i % glassColors.length];
    return Padding(
      padding: const EdgeInsets.all(4),
      child: CustomPaint(
        painter: GlassPainter(color: color, lit: lit),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 66),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            child: Row(
              children: [
                Icon(
                  habitIcon(s.habit.icon),
                  size: 22,
                  color: lit > 0 ? Color.lerp(color, const Color(0xFFFFFFFF), 0.5) : const Color(0xFFC4BCD4),
                ),
                const SizedBox(width: 10),
                Expanded(child: _HabitWords(status: s)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Rows of lanterns, each row on a rope of its own.
  Widget _ropes(double w, double text, List<HabitStatus> list) {
    final most = (w / (84 * math.max(1, text))).floor().clamp(2, 6);
    final rows = <List<(int, HabitStatus)>>[];
    for (final (i, s) in list.indexed) {
      if (i % most == 0) rows.add([]);
      rows.last.add((i, s));
    }
    final cell = w / math.min(most, math.max(2, list.length));
    return Column(
      children: [
        for (final row in rows)
          CustomPaint(
            painter: const RopePainter(),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (k, (i, s)) in row.indexed)
                    SizedBox(
                      width: cell,
                      child: _Tap(
                        key: ValueKey(s.habit.id),
                        status: s,
                        onTap: () => vm.toggleHabit(s),
                        builder: (lit) => _lantern(i, s, lit, ropeAt(w / 2 + (k + 0.5 - row.length / 2) * cell, w)),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _lantern(int i, HabitStatus s, double lit, double rope) => Column(
        children: [
          RepaintBoundary(
            child: AnimatedBuilder(
              animation: frame,
              // Swings from the rope.
              builder: (_, child) => Transform.rotate(
                angle: 0.035 * math.sin(time() * 0.9 + i * 1.9),
                alignment: Alignment.topCenter,
                origin: Offset(0, rope),
                child: child,
              ),
              child: SizedBox(
                height: LanternPainter.tall,
                width: double.infinity,
                child: CustomPaint(
                  painter: LanternPainter(color: lanternColors[i % lanternColors.length], lit: lit, rope: rope, seed: i),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: EdgeInsets.only(top: LanternPainter.middle(rope, i) - 12),
                      child: Icon(
                        habitIcon(s.habit.icon),
                        size: 23,
                        color: lit > 0.35 ? const Color(0xD146181E) : const Color(0xCCDED6EC),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: _HabitWords(status: s, center: true),
          ),
        ],
      );
}

/// A habit's picture and words: a tap ticks it or counts one more, and the picture fills slowly.
class _Tap extends StatelessWidget {
  const _Tap({super.key, required this.status, required this.onTap, required this.builder});

  final HabitStatus status;
  final VoidCallback onTap;
  final Widget Function(double lit) builder;

  @override
  Widget build(BuildContext context) {
    final s = status;
    return TickPop(
      level: s.habit.multi ? s.count : (s.doneToday ? 1 : 0),
      done: s.doneToday,
      child: MergeSemantics(
        child: Semantics(
          button: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: habitFill(s)),
              duration: _moveTime(context, 700),
              curve: Curves.easeOutCubic,
              builder: (_, lit, _) => builder(lit),
            ),
          ),
        ),
      ),
    );
  }
}

Duration _moveTime(BuildContext context, int ms) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : Duration(milliseconds: ms);

/// The name, how far it is today, and the run of days.
class _HabitWords extends StatelessWidget {
  const _HabitWords({required this.status, this.center = false});

  final HabitStatus status;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final s = status;
    final multi = s.habit.multi;
    final far = multi ? '${s.count}/${s.habit.target}' : (s.doneToday ? 'Done' : null);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: center ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Text(
          s.habit.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: center ? TextAlign.center : null,
          style: context.type.labelLarge?.copyWith(fontSize: center ? 13 : 14.5, height: 1.2),
        ),
        if (far != null || s.streak > 1)
          Wrap(
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: center ? WrapAlignment.center : WrapAlignment.start,
            children: [
              if (far != null) Text(far, style: ewText(13.5, 700, width: 82, color: s.doneToday ? c.good : c.muted)),
              if (s.streak > 1)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.local_fire_department_rounded, size: 15, color: c.warn),
                    RollingNumber(value: s.streak, style: ewText(14.5, 760, width: 80, color: c.warn)),
                  ],
                ),
            ],
          ),
      ],
    );
  }
}
