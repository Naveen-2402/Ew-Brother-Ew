import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../core/logical_day.dart';
import '../../../data/repositories.dart';
import '../../../data/settings_keys.dart';
import '../../../domain/models.dart';
import '../../../domain/score.dart';
import '../../app_controller.dart';
import '../../core/theme.dart';
import '../../core/widgets/mascot.dart';

/// The week in one screen, opened from the Sunday summary notification: wins first (tasks
/// done, habit ticks, consistency, best streak, best day), reels against last week, then a
/// focus habit for next week, pinned on Today.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  List<DayRecord>? _days; // the last 14 days, oldest first
  List<HabitStatus> _habits = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = context.read<AppController>();
    final history = context.read<HistoryRepository>();
    final habits = context.read<HabitsRepository>();
    try {
      // The week that ended on Sunday (the summary goes out Sunday evening; tapped on Monday it
      // still shows that week).
      final end = LogicalDay.minusDays(app.today, LogicalDay.parse(app.today).weekday % 7);
      final days = await history.range(LogicalDay.lastDays(end, 14), app.settings.dayResetHour);
      final h = await habits.statuses(app.today);
      if (!mounted) return;
      setState(() {
        _days = days;
        _habits = h;
      });
    } catch (_) {
      if (mounted) setState(() => _days = const []); // database busy: an empty week, not a crash
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final app = context.watch<AppController>();
    final days = _days;
    return Scaffold(
      appBar: AppBar(title: const Text('Your week')),
      body: days == null
          ? const Center(child: CircularProgressIndicator())
          : days.length < 14 // only when the database couldn't be read
              ? Center(child: Text('Nothing to look back on yet.', style: context.type.bodyLarge))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  children: [
                    ..._wins(context, days.sublist(7), days.sublist(0, 7)),
                    const SizedBox(height: 24),
                    Text('Focus for next week', style: context.type.titleLarge),
                    const SizedBox(height: 4),
                    Text('One habit to care about most. It sits on top of Today with its ring.',
                        style: context.type.bodySmall),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('None'),
                          selected: !_habits.any((s) => s.habit.id == app.settings.focusHabit),
                          onSelected: (_) => app.remember({SettingsKeys.focusHabit: ''}),
                        ),
                        for (final s in _habits)
                          ChoiceChip(
                            label: Text(s.habit.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                            selected: app.settings.focusHabit == s.habit.id,
                            onSelected: (_) => app.remember({SettingsKeys.focusHabit: '${s.habit.id}'}),
                          ),
                      ],
                    ),
                    if (_habits.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text('Add a habit to pick one.', style: context.type.bodySmall?.copyWith(color: c.muted)),
                      ),
                    const SizedBox(height: 28),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
                    ),
                  ],
                ),
    );
  }

  List<Widget> _wins(BuildContext context, List<DayRecord> week, List<DayRecord> last) {
    final c = context.ew;
    int sum(List<DayRecord> d, int Function(DayRecord) f) => d.fold(0, (n, r) => n + f(r));
    final tasks = sum(week, (r) => r.tasksDone);
    final tasksBefore = sum(last, (r) => r.tasksDone);
    final ticks = sum(week, (r) => r.habitsDone);
    final due = sum(week, (r) => r.habitsTotal);
    final consistency = due == 0 ? null : (ticks * 100 / due).round().clamp(0, 100);
    final reels = sum(week, (r) => r.reels.total);
    final reelsBefore = sum(last, (r) => r.reels.total);
    final best = week.reduce((a, b) => b.habitsDone + b.tasksDone > a.habitsDone + a.tasksDone ? b : a);
    final streaks = [..._habits]..sort((a, b) => b.streak.compareTo(a.streak));
    final top = streaks.isEmpty || streaks.first.streak == 0 ? null : streaks.first;

    String change(int now, int before) {
      if (before == 0) return now == 0 ? '' : ' · new this week';
      final d = now - before;
      return d == 0 ? ' · same as last week' : ' · ${d > 0 ? '+' : ''}$d on last week';
    }

    final reelLine = reelsBefore == 0
        ? '$reels reels this week'
        : reels == reelsBefore
            ? '$reels reels, the same as last week'
            : reels < reelsBefore
                ? '$reels reels, ${((reelsBefore - reels) * 100 / reelsBefore).round()}% fewer than last week'
                : '$reels reels, ${((reels - reelsBefore) * 100 / reelsBefore).round()}% more than last week';
    final calm = (consistency ?? 0) >= 70 || reels < reelsBefore;
    return [
      Row(
        children: [
          Mascot(size: 52, mood: calm ? MascotMood.cheering : MascotMood.calm, animate: true),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(formatDayRange(week.first.date, week.last.date), style: context.type.labelMedium),
                Text(calm ? 'A good week. Look at it.' : 'A week is a week. Here is what went right.',
                    style: context.type.titleMedium),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 18),
      _Win(icon: Icons.check_circle_outline_rounded, color: c.good, text: '$tasks tasks done${change(tasks, tasksBefore)}'),
      _Win(icon: Icons.local_florist_outlined, color: c.good, text: '$ticks habit ticks'),
      if (consistency != null)
        _Win(icon: Icons.insights_rounded, color: c.good, text: 'Consistency $consistency% of habits due'),
      if (top != null)
        _Win(
          icon: Icons.local_fire_department_rounded,
          color: c.warn,
          text: 'Best streak: ${top.habit.name}, ${top.streak} ${top.streak == 1 ? 'day' : 'days'}',
        ),
      if (best.habitsDone + best.tasksDone > 0)
        _Win(
          icon: Icons.star_rounded,
          color: c.warn,
          text: 'Best day: ${weekdayLong[LogicalDay.parse(best.date).weekday - 1]}',
        ),
      _Win(
        icon: Icons.slow_motion_video_rounded,
        color: reelsBefore == 0 || reels <= reelsBefore ? c.good : c.bad,
        text: reelLine,
      ),
    ];
  }
}

class _Win extends StatelessWidget {
  const _Win({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: context.type.bodyLarge)),
        ],
      ),
    );
  }
}
