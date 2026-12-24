import 'dart:math' as math;

import 'package:flutter/gestures.dart' show Drag;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../data/settings_keys.dart';
import '../../../domain/models.dart';
import '../../../domain/score.dart';
import '../../app.dart';
import '../../app_controller.dart';
import '../../core/habit_icons.dart';
import '../../core/theme.dart';
import '../../core/widgets/brain_mood.dart';
import '../../core/widgets/celebrate.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/mascot.dart';
import '../focus/focus_card.dart';
import '../focus/scene_tools.dart';
import '../habits/habit_editor.dart';
import '../settings/permissions_screen.dart';
import '../settings/settings_screen.dart';
import '../tasks/task_review_sheet.dart';
import '../tasks/task_sheets.dart';
import 'doors.dart';
import 'lake_scene.dart';
import 'sky_scene.dart';
import 'today_alerts.dart';
import 'today_view_model.dart';

/// Answers three questions at a glance: how much did I scroll, what must I do,
/// and which habits are left. Scroll info on top (glance), actions in the bottom half (thumb).
class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<TodayViewModel>();
    final perms = context.select<AppController, bool>((a) => a.permissions.counting);

    return ScenePage(
      onRefresh: vm.load,
      scene: _SkyHeader(vm: vm, page: context.ew.bg),
      children: [
        if (!perms) const _SetupBanner(),
        if (vm.freshStart != null) _FreshStart(line: vm.freshStart!, onClose: vm.closeFreshStart),
        FadeSlideIn(index: 1, child: _Figures(vm: vm)),
        if (vm.loaded) FadeSlideIn(index: 2, child: FocusCard(run: vm.focusRun, today: vm.focusDay)),
        if (vm.loaded) FadeSlideIn(index: 2, child: TodayDoors(now: DateTime.now())),
        SectionTitle(
          'Top 3 today',
          trailing: TextButton(
            onPressed: () => context.read<TabIndex>().value = 1,
            child: const Text('All tasks'),
          ),
        ),
        if (vm.loaded && vm.top.isEmpty)
          EmptyState(line: 'No tasks yet.', action: 'Add a task', onPressed: () => showQuickAddTask(context))
        else
          for (final (i, t) in vm.top.indexed)
            FadeSlideIn(key: ValueKey('top-${t.id}'), index: 2 + i, child: _TaskRow(task: t, onTap: () => vm.toggleTask(t))),
        if (vm.oldTasks.isNotEmpty) _ReviewCard(tasks: vm.oldTasks),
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
        if (vm.focus != null) _FocusCard(status: vm.focus!),
        if (vm.loaded && vm.habitCount == 0)
          EmptyState(line: 'No habits yet.', action: 'Add a habit', onPressed: () => showHabitEditor(context))
        else if (vm.loaded && vm.habitList.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Text(
              vm.pausedToday > 0 ? 'No habits due today.' : 'Rest day: no habits due today.',
              style: context.type.bodyMedium,
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final h in vm.habitList)
                  _HabitChip(key: ValueKey(h.habit.id), status: h, onTap: () => vm.toggleHabit(h)),
              ],
            ),
          ),
        const TodayAlerts(),
      ],
    );
  }
}

/// The top of Today: a village under a sky that follows the clock, where a storm gathers as the reels
/// near the limit. A swipe to the side changes the picture (the village on its meadow, by a lake, or
/// out on the lake); the numbers and buttons stay where they are. Always in the night colours, light
/// on the sky, whatever the app's theme.
class _SkyHeader extends StatefulWidget {
  const _SkyHeader({required this.vm, required this.page});

  final TodayViewModel vm;

  /// The page's own colour, which the land runs out into.
  final Color page;

  /// From the horizon to the end of the meadow or the lake.
  static const _land = 72.0;

  static const _names = ['Village on the meadow', 'Village by the lake', 'Out on the lake'];

  @override
  State<_SkyHeader> createState() => _SkyHeaderState();
}

class _SkyHeaderState extends State<_SkyHeader> {
  late int _view = widget.vm.settings.todayView;
  late final _pages = PageController(initialPage: _view, keepPage: false);
  Drag? _drag;

  /// The user has chosen: later settings don't turn the page any more.
  bool _chosen = false;

  @override
  void didUpdateWidget(_SkyHeader old) {
    super.didUpdateWidget(old);
    final saved = widget.vm.settings.todayView;
    if (_chosen || saved == _view) return;
    // The settings were read only now.
    _view = saved;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_chosen && _pages.hasClients) _pages.jumpToPage(saved);
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _turned(int view) {
    if (view == _view) return;
    HapticFeedback.selectionClick();
    setState(() {
      _view = view;
      _chosen = true;
    });
    context.read<AppController>().remember({SettingsKeys.todayView: '$view'});
  }

  void _go(int view) {
    _chosen = true;
    _pages.animateToPage(view, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
  }

  Widget _picture(int view, double storm) => LayoutBuilder(
        builder: (context, box) {
          const land = _SkyHeader._land;
          if (view == 0) {
            return SkyScene(
              storm: storm,
              land: land,
              front: (light, _, _) => RepaintBoundary(
                child: CustomPaint(painter: VillageHillPainter(light: light, land: land, page: widget.page)),
              ),
            );
          }
          final top = MediaQuery.paddingOf(context).top;
          final out = view == 2;
          // Lake 2: the horizon is behind the first line of the numbers.
          final water = out ? box.maxHeight - top - 90 : land;
          final path = out ? SkyPath(top: math.max(12.0, top - 18)) : const SkyPath();
          return SkyScene(
            storm: storm,
            land: water,
            path: path,
            front: (light, frame, time) => LakeView(
              look: out ? LakeLook.out : LakeLook.below,
              light: light,
              frame: frame,
              time: time,
              land: water,
              path: path,
              page: widget.page,
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final vm = widget.vm;
    final now = DateTime.now();
    final storm = vm.loaded ? stormFor(vm.reelDay.total, vm.settings.softLimit) : 0.0;
    // The whole header takes the swipe, words and buttons too, and hands it to the pictures.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (d) {
        if (_pages.hasClients) _drag = _pages.position.drag(d, () => _drag = null);
      },
      onHorizontalDragUpdate: (d) => _drag?.update(d),
      onHorizontalDragEnd: (d) => _drag?.end(d),
      onHorizontalDragCancel: () => _drag?.cancel(),
      child: Stack(
        children: [
          Positioned.fill(
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(overscroll: false, scrollbars: false),
              // Its own scrolling must not reach the page's pull to refresh.
              child: NotificationListener<ScrollNotification>(
                onNotification: (_) => true,
                child: PageView(
                  controller: _pages,
                  physics: const NeverScrollableScrollPhysics(parent: ClampingScrollPhysics()),
                  onPageChanged: _turned,
                  children: [for (var i = 0; i < _SkyHeader._names.length; i++) _picture(i, storm)],
                ),
              ),
            ),
          ),
          Column(
            children: [
              SizedBox(height: MediaQuery.paddingOf(context).top),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
                child: Row(
                  children: [
                    // The mascot's face follows the day; tap it (or its line) for another line.
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: vm.nextLine,
                      child: Mascot(size: 38, mood: vm.mascotMood, animate: true, nod: vm.nods),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: vm.nextLine,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${weekdayLong[now.weekday - 1]}, ${now.day} ${monthLong[now.month - 1]}',
                              style: skyText(14, 620),
                            ),
                            if (vm.loaded)
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 200),
                                layoutBuilder: (current, previous) => Stack(
                                  alignment: Alignment.centerLeft,
                                  children: [...previous, ?current],
                                ),
                                child: Text(
                                  vm.speech,
                                  key: ValueKey(vm.speech),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: skyText(12.5, 520, height: 1.3),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    _MonitorPill(vm: vm),
                    IconButton(
                      tooltip: 'Settings',
                      iconSize: 26,
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      color: context.ew.text,
                      icon: const Icon(Icons.tune_rounded),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
                      ),
                    ),
                  ],
                ),
              ),
              FadeSlideIn(child: _ReelBlock(vm: vm, pages: _pages)),
              const SizedBox(height: _SkyHeader._land + 40),
            ],
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 8,
            child: Semantics(
              label: 'Picture',
              value: _SkyHeader._names[_view],
              increasedValue: _view < 2 ? _SkyHeader._names[_view + 1] : null,
              decreasedValue: _view > 0 ? _SkyHeader._names[_view - 1] : null,
              onIncrease: _view < 2 ? () => _go(_view + 1) : null,
              onDecrease: _view > 0 ? () => _go(_view - 1) : null,
              child: _PageDots(pages: _pages, count: _SkyHeader._names.length, page: widget.page),
            ),
          ),
        ],
      ),
    );
  }
}

/// Which picture is showing: a dot each, the current one longer.
class _PageDots extends StatelessWidget {
  const _PageDots({required this.pages, required this.count, required this.page});

  final PageController pages;
  final int count;

  /// The colour they stand on.
  final Color page;

  @override
  Widget build(BuildContext context) {
    final ink = page.computeLuminance() > 0.5 ? const Color(0xFF1C1524) : const Color(0xFFF2ECE3);
    return AnimatedBuilder(
      animation: pages,
      builder: (context, _) {
        final ready = pages.hasClients && pages.position.hasContentDimensions;
        final at = ready ? pages.page ?? 0.0 : pages.initialPage.toDouble();
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < count; i++)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 2.5),
                width: 6 + 8 * (1 - (at - i).abs()).clamp(0.0, 1.0),
                height: 6,
                decoration: BoxDecoration(
                  color: ink.withValues(alpha: 0.38 + 0.57 * (1 - (at - i).abs()).clamp(0.0, 1.0)),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Monday or the 1st: a fresh start, closed with the cross.
class _FreshStart extends StatelessWidget {
  const _FreshStart({required this.line, required this.onClose});

  final String line;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
      decoration: BoxDecoration(color: c.good.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          Icon(Icons.flag_rounded, color: c.good, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(line, style: context.type.bodyMedium?.copyWith(color: c.text))),
          IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded, size: 20), onPressed: onClose),
        ],
      ),
    );
  }
}

/// The focus habit from the Sunday review, with this week's ring.
class _FocusCard extends StatelessWidget {
  const _FocusCard({required this.status});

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

/// "3 tasks waiting a week+" with Review: old tasks get a decision instead of piling up.
class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.tasks});

  final List<Task> tasks;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final n = tasks.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Material(
        color: c.warn.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => showTaskReview(context, tasks),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(
              children: [
                Icon(Icons.hourglass_bottom_rounded, size: 20, color: c.warn),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '$n ${n == 1 ? 'task' : 'tasks'} waiting a week+',
                    style: context.type.bodyMedium?.copyWith(color: c.text),
                  ),
                ),
                Text('Review', style: context.type.labelLarge?.copyWith(color: c.warn)),
                Icon(Icons.chevron_right_rounded, color: c.warn),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SetupBanner extends StatelessWidget {
  const _SetupBanner();

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.fromLTRB(18, 14, 12, 14),
      decoration: BoxDecoration(
        color: c.warn.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text('Reel counting is off until setup is done.', style: context.type.bodyMedium),
          ),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c.warn, foregroundColor: c.onAccent),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const PermissionsScreen()),
            ),
            child: const Text('Finish setup'),
          ),
        ],
      ),
    );
  }
}

/// The one loud element: today's reel count, coloured by how close the limit is.
class _ReelBlock extends StatelessWidget {
  const _ReelBlock({required this.vm, required this.pages});

  final TodayViewModel vm;

  /// The pictures behind it: on the last one the brain sits in a boat.
  final PageController pages;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final s = vm.settings;
    final total = vm.reelDay.total;
    final color = c.progress(total, s.softLimit);
    final ratio = (total / s.softLimit).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (child, a) => FadeTransition(opacity: a, child: child),
                child: Text(
                  '$total',
                  key: ValueKey(total),
                  style: context.type.displayLarge?.copyWith(
                    color: color,
                    shadows: const [Shadow(color: Color(0x80100A1C), blurRadius: 14)],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('reels today', style: skyText(16, 620)),
                      Text(moodLine(vm.mood), style: skyText(12.5, 520, height: 1.3)),
                    ],
                  ),
                ),
              ),
              RowboatSeat(pages: pages, page: 2, child: BrainMoodIcon(mood: vm.mood, size: 76)),
            ],
          ),
          const SizedBox(height: 18),
          TweenAnimationBuilder<double>(
            tween: Tween(end: ratio),
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => CustomPaint(
              size: const Size(double.infinity, 18),
              painter: _TickRulerPainter(value: v, fill: color, empty: c.text.withValues(alpha: 0.28)),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _AppCount(color: c.insta, label: 'Reels', value: vm.reelDay.instagram),
              const SizedBox(width: 18),
              _AppCount(color: c.shorts, label: 'Shorts', value: vm.reelDay.youtube),
              const Spacer(),
              Text(
                s.limitOn ? 'limit ${s.limitToday}' : 'no limit',
                style: skyText(13, 600),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Progress drawn as a row of ticks, like a ruler filling up. Every 5th tick is taller.
class _TickRulerPainter extends CustomPainter {
  _TickRulerPainter({required this.value, required this.fill, required this.empty});

  final double value;
  final Color fill;
  final Color empty;

  @override
  void paint(Canvas canvas, Size size) {
    const tick = 3.0;
    const minGap = 4.0;
    final count = ((size.width + minGap) / (tick + minGap)).floor().clamp(10, 80);
    final gap = (size.width - count * tick) / (count - 1);
    final lit = (value * count).round();
    for (var i = 0; i < count; i++) {
      final major = i % 5 == 4;
      final h = major ? size.height : size.height * 0.62;
      final x = i * (tick + gap);
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, size.height - h, tick, h),
        const Radius.circular(1.5),
      );
      canvas.drawRRect(r, Paint()..color = i < lit ? fill : empty);
    }
  }

  @override
  bool shouldRepaint(_TickRulerPainter old) => old.value != value || old.fill != fill || old.empty != empty;
}

class _AppCount extends StatelessWidget {
  const _AppCount({required this.color, required this.label, required this.value});

  final Color color;
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text('$label ', style: skyText(13, 560)),
        Text('$value', style: skyText(15, 680)),
      ],
    );
  }
}

/// Small on/off pill in the header. Replaces the big monitoring card.
class _MonitorPill extends StatelessWidget {
  const _MonitorPill({required this.vm});

  final TodayViewModel vm;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final on = vm.settings.monitorOn;
    final tone = on ? c.good : c.warn;
    return Semantics(
      button: true,
      toggled: on,
      label: on ? 'Monitoring on. Tap to pause.' : 'Monitoring paused. Tap to resume.',
      excludeSemantics: true,
      child: SizedBox(
        height: 48,
        child: Center(
          child: Material(
            color: const Color(0x66130E22), // dark glass on the sky
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => vm.setMonitor(!on),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 7, 12, 7),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: tone, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 7),
                    Text(on ? 'Watching' : 'Paused', style: context.type.labelMedium?.copyWith(color: tone)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Three figures in a ruled row, no card: score, screen time, what's left.
class _Figures extends StatelessWidget {
  const _Figures({required this.vm});

  final TodayViewModel vm;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final s = vm.settings;
    final score = vm.score;
    final scoreColor = score >= 70 ? c.good : (score >= 40 ? c.warn : c.bad);
    final left = s.limitToday - vm.reelDay.total;
    Widget rule() => Container(width: 1, height: 34, color: c.surfaceHigh);

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: Border.symmetric(horizontal: BorderSide(color: c.surfaceHigh)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _Figure(
              lead: true,
              value: '$score',
              unit: '/100',
              label: 'day score',
              color: scoreColor,
            ),
          ),
          rule(),
          Expanded(child: _Figure(value: formatDuration(vm.screenSeconds), label: 'screen time')),
          rule(),
          Expanded(
            child: s.limitOn
                ? _Figure(
                    value: left > 0 ? '$left' : '0',
                    label: left > 0 ? 'reels left' : 'limit hit',
                    color: left > 0 ? null : c.bad,
                  )
                : _Figure(value: formatDuration(vm.reelDay.seconds), label: 'on reels'),
          ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label, this.unit, this.color, this.lead = false});

  /// First figure sits on the page margin; the others get room after the rule.
  final bool lead;
  final String value;
  final String label;
  final String? unit;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Padding(
      padding: EdgeInsets.only(left: lead ? 0 : 14, right: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              text: value,
              style: ewText(24, 760, width: 82, color: color ?? c.text, height: 1.1),
              children: [
                if (unit != null) TextSpan(text: unit, style: ewText(12, 560, color: c.muted)),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.fade,
            softWrap: false,
          ),
          const SizedBox(height: 2),
          Text(label, style: context.type.bodySmall, maxLines: 1),
        ],
      ),
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({required this.task, required this.onTap});

  final Task task;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            CheckDot(done: task.isDone, onTap: onTap),
            Expanded(
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                style: context.type.bodyLarge!.copyWith(
                  color: task.isDone ? c.muted : c.text,
                  decoration: task.isDone ? TextDecoration.lineThrough : null,
                  decorationColor: c.muted,
                ),
                child: Text(task.title, maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
            ),
            if (task.repeatDaily)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Icon(Icons.repeat_rounded, size: 18, color: c.muted),
              ),
          ],
        ),
      ),
    );
  }
}

class _HabitChip extends StatelessWidget {
  const _HabitChip({super.key, required this.status, required this.onTap});

  final HabitStatus status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final done = status.doneToday;
    return TickPop(
      level: status.habit.multi ? status.count : (done ? 1 : 0),
      done: done,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: done ? c.good.withValues(alpha: 0.14) : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: done ? c.good.withValues(alpha: 0.55) : c.surfaceHigh, width: 1.5),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (done)
                  DrawnCheck(color: c.good, size: 19)
                else
                  Icon(habitIcon(status.habit.icon), size: 19, color: c.muted),
                const SizedBox(width: 8),
                Text(
                  status.habit.name,
                  style: context.type.labelLarge?.copyWith(color: done ? c.muted : c.text),
                ),
                if (status.habit.multi) ...[
                  const SizedBox(width: 8),
                  Text(
                    '${status.count}/${status.habit.target}',
                    style: ewText(13.5, 700, width: 82, color: done ? c.good : c.muted),
                  ),
                ],
                if (status.streak > 1) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.local_fire_department_rounded, size: 15, color: c.warn),
                  RollingNumber(value: status.streak, style: ewText(15, 760, width: 80, color: c.warn)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
