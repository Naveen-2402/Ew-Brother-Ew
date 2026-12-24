import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../core/logical_day.dart';
import '../../../data/repositories.dart';
import '../../../data/settings_keys.dart';
import '../../../domain/models.dart';
import '../../../domain/score.dart';
import '../../app_controller.dart';
import '../../core/habit_icons.dart';
import '../../core/theme.dart';
import '../../core/widgets/mascot.dart';
import '../focus/scene_tools.dart';
import '../habits/garden_scene.dart';
import '../stats/mountain_scene.dart';
import '../today/sky_scene.dart';
import 'review_scene.dart';

/// What the week comes to, against the week before it.
class WeekReview {
  WeekReview(this.week, this.last, this.habits)
      : tasks = _sum(week, (r) => r.tasksDone),
        ticks = _sum(week, (r) => r.habitsDone),
        reels = _sum(week, (r) => r.reels.total),
        _due = _sum(week, (r) => r.habitsTotal),
        _tasksBefore = _sum(last, (r) => r.tasksDone),
        _reelsBefore = _sum(last, (r) => r.reels.total);

  /// Seven days each, oldest first.
  final List<DayRecord> week;
  final List<DayRecord> last;
  final List<HabitStatus> habits;

  final int tasks;
  final int ticks;
  final int reels;
  final int _due;
  final int _tasksBefore;
  final int _reelsBefore;

  static int _sum(List<DayRecord> days, int Function(DayRecord) f) => days.fold(0, (n, r) => n + f(r));

  String get dates => formatDayRange(week.first.date, week.last.date);

  /// Share of the due habits that were done, 0 to 100. Null when none was due.
  int? get consistency => _due == 0 ? null : (ticks * 100 / _due).round().clamp(0, 100);

  bool get good => (consistency ?? 0) >= 70 || reels < _reelsBefore;

  /// The longest streaks first.
  late final List<HabitStatus> byStreak = [...habits]..sort((a, b) => b.streak.compareTo(a.streak));

  String? get bestStreak {
    final top = byStreak.firstOrNull;
    if (top == null || top.streak == 0) return null;
    return 'Best streak: ${top.habit.name}, ${top.streak} ${top.streak == 1 ? 'day' : 'days'}';
  }

  String? get bestDay {
    final best = week.reduce((a, b) => b.habitsDone + b.tasksDone > a.habitsDone + a.tasksDone ? b : a);
    if (best.habitsDone + best.tasksDone == 0) return null;
    return 'Best day: ${weekdayLong[LogicalDay.parse(best.date).weekday - 1]}';
  }

  /// Null when there is nothing to compare.
  String? get tasksChange {
    if (_tasksBefore == 0) return tasks == 0 ? null : 'New this week';
    final d = tasks - _tasksBefore;
    return d == 0 ? 'The same as last week' : '${d > 0 ? '+' : ''}$d on last week';
  }

  bool get moreReels => _reelsBefore > 0 && reels > _reelsBefore;

  /// Null when there is nothing to compare.
  String? get reelsChange {
    if (_reelsBefore == 0) return null;
    if (reels == _reelsBefore) return 'The same as last week';
    final percent = ((reels - _reelsBefore).abs() * 100 / _reelsBefore).round();
    return '$percent% ${moreReels ? 'more' : 'fewer'} than last week';
  }
}

/// The week as drawn pages to swipe through, opened from the Sunday summary notification: how it
/// went, a lantern for each finished task, the habits' plants, the reels as mountains, and at
/// sunrise a focus habit for next week, pinned on Today.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  final _pages = PageController();
  int _page = 0;
  bool _loaded = false;
  WeekReview? _week; // null when the database couldn't be read

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = context.read<AppController>();
    final history = context.read<HistoryRepository>();
    final habits = context.read<HabitsRepository>();
    WeekReview? week;
    try {
      // The week that ended on Sunday (the summary goes out Sunday evening; tapped on Monday it
      // still shows that week).
      final end = LogicalDay.minusDays(app.today, LogicalDay.parse(app.today).weekday % 7);
      final days = await history.range(LogicalDay.lastDays(end, 14), app.settings.dayResetHour);
      final statuses = await habits.statuses(app.today);
      if (days.length == 14) week = WeekReview(days.sublist(7), days.sublist(0, 7), statuses);
    } catch (_) {
      // Database busy: an empty week, not a crash.
    }
    if (!mounted) return;
    setState(() {
      _week = week;
      _loaded = true;
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(_page + 1);
    } else {
      _pages.nextPage(duration: const Duration(milliseconds: 380), curve: Curves.easeInOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final week = _week;
    final pages = <Widget>[
      if (week == null)
        _Page(
          hour: 18.2,
          land: 60,
          room: 220,
          front: _village,
          words: [if (_loaded) Text('Nothing to look back on yet.', style: skyText(20, 640))],
        )
      else ...[
        _Start(week: week),
        _Tasks(week: week),
        if (week.habits.isNotEmpty || week.ticks > 0) _Habits(week: week),
        _Reels(week: week),
        _NextWeek(habits: week.habits),
      ],
    ];
    final last = _page >= pages.length - 1;
    return NightTheme(
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: PageView(
                controller: _pages,
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  // Only the page in front and its neighbours move.
                  for (final (i, page) in pages.indexed) TickerMode(enabled: (i - _page).abs() <= 1, child: page),
                ],
              ),
            ),
            // Shade behind the dots and the button.
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: _Page.landOf(context, 24),
              child: const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x000A1230), Color(0x990A1230)],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  SizedBox(
                    height: _Page.bar,
                    child: Row(
                      children: [
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Close',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        const SizedBox(width: 4),
                        Expanded(child: Text('Your week', style: skyText(18, 680))),
                      ],
                    ),
                  ),
                  const Spacer(),
                  SizedBox(
                    height: _Page.foot,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: [
                          if (pages.length > 1) _Dots(count: pages.length, page: _page),
                          const Spacer(),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: EwColors.dark.text,
                              foregroundColor: const Color(0xFF1C1524),
                            ),
                            onPressed: last ? () => Navigator.of(context).pop() : _next,
                            child: Text(last ? 'Done' : 'Next'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.page});

  final int count;
  final int page;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Page ${page + 1} of $count',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              margin: const EdgeInsets.only(right: 7),
              width: i == page ? 22 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: i == page ? const Color(0xFFF2ECE3) : const Color(0x80F2ECE3),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
        ],
      ),
    );
  }
}

typedef _Front = Widget Function(ValueListenable<SkyLight> light, Listenable frame, double Function() time);

Widget _village(ValueListenable<SkyLight> light, Listenable frame, double Function() time) =>
    Builder(builder: (context) => _hill(light, _Page.landOf(context, 60)));

Widget _hill(ValueListenable<SkyLight> light, double land) => RepaintBoundary(
      child: SizedBox.expand(
        child: CustomPaint(painter: VillageHillPainter(light: light, land: land, page: const Color(0xFF141626))),
      ),
    );

/// One page: its own hour of the day, the words on the sky and the picture below them.
class _Page extends StatelessWidget {
  const _Page({required this.hour, required this.land, required this.room, required this.front, required this.words});

  final double hour;

  /// Land above the buttons, px.
  final double land;

  /// What the picture needs above the buttons; the words get the rest.
  final double room;
  final _Front front;
  final List<Widget> words;

  /// The bar on top and the one with the buttons.
  static const bar = 56.0;
  static const foot = 84.0;

  /// The land of a page down to the edge of the screen.
  static double landOf(BuildContext context, double land) => land + foot + MediaQuery.paddingOf(context).bottom;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final still = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final head = padding.top + bar;
        // On a low screen the words keep a third of it.
        final below = math.min(room + foot + padding.bottom, (box.maxHeight - head) * 0.68);
        final top = box.maxHeight - below;
        return Stack(
          children: [
            Positioned.fill(
              child: SkyScene(
                hour: hour,
                land: landOf(context, land),
                // The sun and the moon stay clear of the words.
                path: SkyPath(from: 0.12, span: 0.76, top: top),
                // With animations off everything has already arrived.
                front: (light, frame, time) => front(light, frame, still ? () => 60 : time),
              ),
            ),
            // Shade behind the words.
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: top + 40,
              child: const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x800A1230), Color(0x800A1230), Color(0x000A1230)],
                      stops: [0, 0.78, 1],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: head,
              height: math.max(0.0, top - head),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: words),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The number a page is about.
class _Number extends StatelessWidget {
  const _Number({required this.number, required this.of});

  final int number;
  final String of;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(fit: BoxFit.scaleDown, child: Text('$number', style: skyText(72, 800, width: 84, height: 1))),
            Text(of, style: skyText(20, 660)),
          ],
        ),
      );
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: skyText(16, 560))),
          ],
        ),
      );
}

class _Start extends StatelessWidget {
  const _Start({required this.week});

  final WeekReview week;

  @override
  Widget build(BuildContext context) {
    final bestDay = week.bestDay;
    return _Page(
      hour: 18.2,
      land: 60,
      room: 220,
      front: _village,
      words: [
        Align(
          alignment: Alignment.centerLeft,
          child: Mascot(size: 76, mood: week.good ? MascotMood.cheering : MascotMood.calm, animate: true),
        ),
        const SizedBox(height: 16),
        Text(week.dates, style: skyText(16, 600)),
        const SizedBox(height: 4),
        Text(
          week.good ? 'A good week. Look at it.' : 'A week is a week. Here is what went right.',
          style: skyText(30, 740, height: 1.15),
        ),
        if (bestDay != null) _Line(icon: Icons.star_rounded, color: context.ew.warn, text: bestDay),
      ],
    );
  }
}

class _Tasks extends StatelessWidget {
  const _Tasks({required this.week});

  final WeekReview week;

  static const _land = 40.0;
  static const _room = 330.0;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final n = week.tasks;
    final change = week.tasksChange;
    return _Page(
      hour: 21.5,
      land: _land,
      room: _room,
      front: (light, frame, time) => LayoutBuilder(
        builder: (context, box) {
          final land = _Page.landOf(context, _land);
          return Stack(
            fit: StackFit.expand,
            children: [
              _hill(light, land),
              RepaintBoundary(
                child: CustomPaint(
                  painter: LanternsPainter(
                    count: n,
                    top: math.max(box.maxHeight - _Page.landOf(context, _room), box.maxHeight * 0.36),
                    land: land,
                    time: time,
                    repaint: frame,
                  ),
                ),
              ),
            ],
          );
        },
      ),
      words: [
        _Number(number: n, of: n == 1 ? 'task done' : 'tasks done'),
        if (change != null) _Line(icon: Icons.check_circle_outline_rounded, color: c.good, text: change),
        if (n > 0)
          _Line(
            icon: Icons.light_mode_outlined,
            color: c.warn,
            text: n > LanternsPainter.most ? 'More than the sky has room for.' : 'A lantern for each of them.',
          ),
      ],
    );
  }
}

class _Habits extends StatefulWidget {
  const _Habits({required this.week});

  final WeekReview week;

  @override
  State<_Habits> createState() => _HabitsState();
}

class _HabitsState extends State<_Habits> {
  static const _hour = 9.0;
  static const _land = 160.0;

  /// The longest streaks: more beds have no room.
  late final _shown = widget.week.byStreak.take(5).toList();
  late final _plants = [for (final h in _shown) Plant(h.habit.id, h.habit.plant)];

  @override
  void dispose() {
    for (final p in _plants) {
      p.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final week = widget.week;
    final consistency = week.consistency;
    final streak = week.bestStreak;
    return _Page(
      hour: _hour,
      land: _land,
      room: _land + 90,
      front: (light, frame, time) => LayoutBuilder(
        builder: (context, box) {
          final land = _Page.landOf(context, _land);
          return Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(child: CustomPaint(painter: GardenFencePainter(light: light, land: land))),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: land - 12,
                child: RepaintBoundary(child: CustomPaint(painter: LawnPainter(light: SkyLight(_hour), index: 0))),
              ),
              RepaintBoundary(
                child: CustomPaint(
                  painter: WeekBedsPainter(
                    plants: _plants,
                    tags: [for (final h in _shown) (habitIcon(h.habit.icon), h.streak)],
                    light: light,
                    land: land,
                    time: time,
                    repaint: frame,
                  ),
                ),
              ),
            ],
          );
        },
      ),
      words: [
        _Number(number: week.ticks, of: week.ticks == 1 ? 'habit tick' : 'habit ticks'),
        if (consistency != null)
          _Line(icon: Icons.insights_rounded, color: c.good, text: 'Consistency $consistency% of habits due'),
        if (streak != null) _Line(icon: Icons.local_fire_department_rounded, color: c.warn, text: streak),
      ],
    );
  }
}

class _Reels extends StatelessWidget {
  const _Reels({required this.week});

  final WeekReview week;

  static const _hour = 14.0;

  @override
  Widget build(BuildContext context) {
    final water = waterColor(SkyLight(_hour));
    final c = waterWords(water);
    final change = week.reelsChange;
    final days = [for (final r in week.week) LogicalDay.parse(r.date).weekday - 1];
    final tall = Mountains.heightOf(context);
    final data = RangeData(
      values: [for (final r in week.week) r.reels.total.toDouble()],
      parts: [for (final r in week.week) r.reels.instagram.toDouble()],
      tone: c.shorts,
      partTone: c.insta,
      average: week.reels / 7,
      labels: [for (final d in days) weekdayShort[d]],
      titles: [for (final d in days) weekdayLong[d]],
      numbers: [for (final r in week.week) '${r.reels.total}'],
    );
    return _Page(
      hour: _hour,
      land: Mountains.lake,
      room: tall,
      front: (light, _, _) => LayoutBuilder(
        builder: (context, box) {
          final foot = _Page.landOf(context, 0);
          return Stack(
            children: [
              Positioned(left: 0, right: 0, bottom: 0, height: foot + 1, child: ColoredBox(color: water)),
              Positioned(
                left: 0,
                right: 0,
                bottom: foot,
                height: tall,
                child: Mountains(data: data, light: light, page: water, drag: false),
              ),
            ],
          );
        },
      ),
      words: [
        _Number(number: week.reels, of: week.reels == 1 ? 'reel this week' : 'reels this week'),
        if (change != null)
          _Line(
            icon: Icons.slow_motion_video_rounded,
            color: week.moreReels ? c.bad : c.good,
            text: change,
          ),
      ],
    );
  }
}

class _NextWeek extends StatelessWidget {
  const _NextWeek({required this.habits});

  final List<HabitStatus> habits;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final focus = app.settings.focusHabit;
    return _Page(
      hour: 7,
      land: 60,
      room: 180,
      front: _village,
      words: [
        Text('Focus for next week', style: skyText(30, 740, height: 1.15)),
        const SizedBox(height: 6),
        Text('One habit to care about most. It sits on top of Today with its ring.', style: skyText(15.5, 540)),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            _Choice(
              name: 'None',
              chosen: !habits.any((s) => s.habit.id == focus),
              onChosen: () => app.remember({SettingsKeys.focusHabit: ''}),
            ),
            for (final s in habits)
              _Choice(
                name: s.habit.name,
                icon: habitIcon(s.habit.icon),
                chosen: focus == s.habit.id,
                onChosen: () => app.remember({SettingsKeys.focusHabit: '${s.habit.id}'}),
              ),
          ],
        ),
        if (habits.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Add a habit to pick one.', style: skyText(14, 540)),
          ),
      ],
    );
  }
}

/// A habit to pick: dark glass on the sky, light when chosen.
class _Choice extends StatelessWidget {
  const _Choice({required this.name, this.icon, required this.chosen, required this.onChosen});

  final String name;
  final IconData? icon;
  final bool chosen;
  final VoidCallback onChosen;

  @override
  Widget build(BuildContext context) {
    final ink = chosen ? const Color(0xFF1C1524) : EwColors.dark.text;
    return ChoiceChip(
      avatar: icon == null ? null : Icon(icon, size: 18, color: ink),
      label: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
      labelStyle: ewText(14.5, chosen ? 680 : 560, color: ink),
      showCheckmark: false,
      backgroundColor: const Color(0x99130E22),
      selectedColor: EwColors.dark.text,
      side: BorderSide(color: chosen ? EwColors.dark.text : const Color(0x66F2ECE3), width: 1.5),
      selected: chosen,
      onSelected: (_) => onChosen(),
    );
  }
}
