import 'models.dart';

/// Streak lengths and lifetime counts worth a card. Each shows once per habit.
const streakMilestones = [7, 21, 30, 50, 100, 200, 365];
const lifetimeMilestones = [50, 100, 250, 500];

/// A habit reached a [streak] of [n] days, or was done [n] times in all ([multi]: full days).
class Milestone {
  const Milestone({required this.habit, required this.n, required this.streak, this.multi = false});

  final String habit;
  final int n;
  final bool streak;
  final bool multi;
}

/// Milestones [statuses] reach that aren't in [seen] (keys "habitId:s21", "habitId:l100").
/// Per habit and kind only the highest new one is returned, and every reached one goes into
/// the returned set, so a lower one never shows later.
({List<Milestone> fresh, Set<String> seen}) newMilestones(List<HabitStatus> statuses, Set<String> seen) {
  final fresh = <Milestone>[];
  final all = {...seen};
  for (final s in statuses) {
    for (final (kind, value, steps) in [
      ('s', s.streak, streakMilestones),
      ('l', s.totalDone, lifetimeMilestones),
    ]) {
      Milestone? top;
      for (final m in steps) {
        if (value < m) break;
        if (all.add('${s.habit.id}:$kind$m')) {
          top = Milestone(habit: s.habit.name, n: m, streak: kind == 's', multi: s.habit.multi);
        }
      }
      if (top != null) fresh.add(top);
    }
  }
  return (fresh: fresh, seen: all);
}
