import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../core/logical_day.dart';
import '../../../data/focus_repository.dart';
import '../../../data/repositories.dart';
import '../../../data/settings_keys.dart';
import '../../../domain/focus.dart';
import '../../../domain/messages.dart';
import '../../../domain/milestones.dart';
import '../../../domain/models.dart';
import '../../../domain/score.dart';
import '../../app_controller.dart';
import '../../core/celebrations.dart';
import '../../core/widgets/common.dart';

class TodayViewModel extends ChangeNotifier {
  TodayViewModel({
    required this.app,
    required this.reels,
    required this.tasks,
    required this.habits,
    required this.usage,
    required this.history,
    required this.timer,
    required this.celebrations,
  }) {
    app.addListener(_onApp);
    app.signal.addListener(load);
    load();
  }

  factory TodayViewModel.of(BuildContext c) => TodayViewModel(
        app: c.read<AppController>(),
        reels: c.read<ReelsRepository>(),
        tasks: c.read<TasksRepository>(),
        habits: c.read<HabitsRepository>(),
        usage: c.read<UsageRepository>(),
        history: c.read<HistoryRepository>(),
        timer: c.read<FocusRepository>(),
        celebrations: c.read<Celebrations>(),
      );

  final AppController app;
  final ReelsRepository reels;
  final TasksRepository tasks;
  final HabitsRepository habits;
  final UsageRepository usage;
  final HistoryRepository history;
  final FocusRepository timer;
  final Celebrations celebrations;

  ReelDay reelDay = const ReelDay.empty('');
  int screenSeconds = 0;
  List<Task> top = const [];
  /// Habits due today (resting ones are left out, so they never lower the score).
  List<HabitStatus> habitList = const [];

  /// All habits, resting ones included (0 = none made yet).
  int habitCount = 0;

  /// This week (Monday to Sunday) over all habits: due days done, and due days in all.
  int weekDone = 0;
  int weekDue = 0;

  /// Habits paused today.
  int pausedToday = 0;

  /// Every habit's status, resting and paused ones included.
  List<HabitStatus> _all = const [];

  /// The focus habit picked on the Sunday review, pinned on Today (null: none, or it's gone).
  /// A getter, so a new pick shows at once.
  HabitStatus? get focus => _all.where((x) => x.habit.id == settings.focusHabit).firstOrNull;

  /// Monday or the 1st of the month: a fresh-start line until it's closed.
  String? freshStart;

  /// Open one-off tasks on the list a week or more, not starred and not set aside today:
  /// offered in the review card.
  List<Task> oldTasks = const [];

  /// The focus timer: what's running now, and today's sessions.
  FocusRun? focusRun;
  FocusDay focusDay = (sessions: 0, minutes: 0);
  int topDone = 0;
  int topTotal = 0;
  bool loaded = false;

  String _loadedDay = '';
  DateTime _usageAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _disposed = false;
  int _generation = 0;

  AppSettings get settings => app.settings;

  int get _habitsDone => habitList.where((h) => h.doneToday).length;

  /// The day's mood: reels pull it down, habits and top tasks lift it.
  BrainMood get mood => dayMood(
        reels: reelDay.total,
        habitsDone: _habitsDone,
        habitsTotal: habitList.length,
        topDone: topDone,
        topTotal: topTotal,
      );

  MascotMood get mascotMood => mascotMoodFor(
        reels: reelDay.total,
        limit: settings.softLimit,
        habitsDone: _habitsDone,
        habitsTotal: habitList.length,
        topDone: topDone,
        topTotal: topTotal,
        hour: DateTime.now().hour,
      );

  int _line = 0;

  /// The mascot's line on Today; [nextLine] (tap the mascot) shows another.
  String get speech {
    final lines = mascotLines(
      mascotMood,
      habitsDone: _habitsDone,
      habitsTotal: habitList.length,
      reels: reelDay.total,
      limit: settings.softLimit,
    );
    return lines[_line % lines.length];
  }

  void nextLine() {
    _line++;
    _notify();
  }

  /// Goes up on each tick made on Today: the mascot nods.
  int nods = 0;

  int get score => dailyScore(
        habitsDone: _habitsDone,
        habitsTotal: habitList.length,
        topDone: topDone,
        topTotal: topTotal,
        reels: reelDay.total,
        limit: settings.softLimit,
      );

  void _onApp() {
    if (app.today != _loadedDay) {
      load();
    } else {
      _notify(); // settings such as the limit changed colours/labels
    }
  }

  /// Reloads everything. Overlapping loads can finish out of order; only the newest is applied.
  /// Errors (e.g. the database closed for a restore) keep the last good data on screen.
  Future<void> load() async {
    if (!app.database.isOpen) return;
    final gen = ++_generation;
    try {
      await _load(gen);
    } catch (_) {
      // The next signal (restore finished, resume, new data) loads again.
    }
  }

  Future<void> _load(int gen) async {
    final today = app.today;
    await tasks.rollover(app.dayStart);
    final r = await reels.day(today);
    final t = await tasks.list(app.dayStart);
    final h = await habits.statuses(today);
    final skipped = await tasks.reviewSkipped(today);
    final run = await timer.running();
    final sessions = await timer.day(app.dayStart);
    if (gen != _generation || _disposed) return;

    final starredOpen = t.open.where((x) => x.isTop3).toList();
    final starredDone = t.doneToday.where((x) => x.isTop3).toList();
    if (starredOpen.isNotEmpty || starredDone.isNotEmpty) {
      top = [...starredOpen, ...starredDone].take(3).toList();
      topTotal = starredOpen.length + starredDone.length;
      topDone = starredDone.length;
    } else {
      // Nothing starred: the first open tasks stand in for the top 3.
      // Finished tasks keep their slot so finishing work raises the score.
      final done = t.doneToday.take(3).toList();
      top = [...t.open.take(3 - done.length), ...done];
      topTotal = top.length;
      topDone = done.length;
    }
    reelDay = r;
    focusRun = run;
    focusDay = sessions;
    habitList = h.where((x) => x.dueToday).toList();
    habitCount = h.length;
    weekDone = h.fold(0, (n, x) => n + x.weekDone);
    weekDue = h.fold(0, (n, x) => n + x.weekDue);
    pausedToday = h.where((x) => x.habit.pausedOn(today) != null).length;
    _all = h;
    oldTasks = t.open
        .where((x) =>
            !x.repeatDaily &&
            !x.isTop3 &&
            !skipped.contains(x.id) &&
            x.daysOpen(today, settings.dayResetHour) >= Task.oldAfterDays)
        .toList();
    _loadedDay = today;
    loaded = true;
    _celebrate(today, h);
    _notify();

    final fresh = await _freshLine(today);
    if (gen != _generation || _disposed) return;
    freshStart = settings.freshStartSeen == today ? null : fresh; // closed while it loaded
    _notify();

    // Screen time: ask Android at most once a minute.
    final now = DateTime.now();
    if (now.difference(_usageAt) > const Duration(minutes: 1)) {
      _usageAt = now;
      await usage.refreshDay(today, settings.dayResetHour, until: now);
    }
    final totals = await usage.totals([today]);
    if (gen != _generation || _disposed) return;
    screenSeconds = totals[today] ?? 0;
    _notify();
  }

  /// "New week" on Mondays (or "keep the run going" after a good one) and "new month" on the
  /// 1st, until closed that day.
  Future<String?> _freshLine(String today) async {
    final d = LogicalDay.parse(today);
    if (settings.freshStartSeen == today || (d.weekday != DateTime.monday && d.day != 1)) return null;
    if (_freshDay == today) return _freshCached; // worked out once a day
    String line;
    if (d.day == 1) {
      line = 'New month, clean slate. Pick one habit to own this month.';
    } else {
      final week = await history.range(LogicalDay.lastDays(LogicalDay.minusDays(today, 1), 7), settings.dayResetHour);
      final due = week.fold(0, (n, r) => n + r.habitsTotal);
      final done = week.fold(0, (n, r) => n + r.habitsDone);
      final pct = due == 0 ? 0 : (done * 100 / due).round().clamp(0, 100);
      line = pct >= 70
          ? 'Keep the run going. Last week: $pct% of habits done.'
          : 'New week, clean slate. Last week is done; this one is yours.';
    }
    _freshDay = today;
    return _freshCached = line;
  }

  String? _freshDay;
  String? _freshCached;

  void closeFreshStart() {
    freshStart = null;
    app.remember({SettingsKeys.freshStartSeen: app.today});
    _notify();
  }

  /// Day complete (once a day) and new milestones (once each), shown over every tab. Recorded
  /// even with Celebrations off, so turning it on later doesn't replay old ones. The first
  /// check ever only records what is already reached.
  void _celebrate(String today, List<HabitStatus> all) {
    final s = settings;
    final seen = s.celebratedMilestones;
    final m = newMilestones(all, seen ?? const {});
    final record = <String, String>{
      if (seen == null || m.seen.length != seen.length) SettingsKeys.celebratedMilestones: m.seen.join(','),
    };
    final allDone = habitList.isNotEmpty && habitList.every((x) => x.doneToday);
    if (allDone && s.celebratedDay != today) {
      record[SettingsKeys.celebratedDay] = today;
      if (s.celebrations) {
        final t = dayCompleteText(habitList.length);
        celebrations.add(Celebration(CelebrationKind.dayComplete, title: t.title, line: t.line));
      }
    }
    if (s.celebrations && seen != null) {
      for (final x in m.fresh) {
        final t = milestoneText(x);
        celebrations.add(Celebration(CelebrationKind.milestone, title: t.title, line: t.line));
      }
    }
    if (record.isNotEmpty) app.remember(record);
  }

  Future<void> toggleTask(Task t) async {
    tickHaptic();
    if (!t.isDone) {
      nods++;
      if (t.isTop3 && settings.celebrations) celebrations.add(Celebration(CelebrationKind.burst));
    }
    await tasks.setDone(t.id, !t.isDone);
  }

  Future<void> toggleHabit(HabitStatus h) async {
    tickHaptic();
    if (h.habit.multi || !h.doneToday) nods++;
    if (h.habit.multi) {
      await habits.addCount(h.habit.id, app.today, 1);
    } else {
      await habits.setDone(h.habit.id, app.today, !h.doneToday);
    }
  }

  Future<void> setMonitor(bool on) => app.setFlag(SettingsKeys.monitorOn, on);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    app.removeListener(_onApp);
    app.signal.removeListener(load);
    super.dispose();
  }
}
