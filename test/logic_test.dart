import 'package:ew_brother_ew/core/format.dart';
import 'package:ew_brother_ew/core/logical_day.dart';
import 'package:ew_brother_ew/domain/focus.dart';
import 'package:ew_brother_ew/domain/library.dart';
import 'package:ew_brother_ew/domain/messages.dart';
import 'package:ew_brother_ew/domain/milestones.dart';
import 'package:ew_brother_ew/domain/models.dart';
import 'package:ew_brother_ew/domain/score.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LogicalDay (4 AM reset)', () {
    test('2 AM belongs to the previous day', () {
      expect(LogicalDay.keyFor(DateTime(2026, 11, 2, 2, 30), 4), '2026-11-01');
    });
    test('4 AM starts the new day', () {
      expect(LogicalDay.keyFor(DateTime(2026, 11, 2, 4, 0), 4), '2026-11-02');
    });
    test('midnight reset is a plain calendar day', () {
      expect(LogicalDay.keyFor(DateTime(2026, 11, 2, 0, 1), 0), '2026-11-02');
    });
    test('minusDays crosses months', () {
      expect(LogicalDay.minusDays('2026-03-01', 1), '2026-02-28');
    });
    test('lastDays is oldest first and ends today', () {
      final d = LogicalDay.lastDays('2026-11-01', 7);
      expect(d.length, 7);
      expect(d.first, '2026-10-26');
      expect(d.last, '2026-11-01');
    });
    test('weekBit: Sunday 1, Monday 2, Saturday 64 (same as LogicalDay.kt)', () {
      expect(LogicalDay.weekBit('2026-11-01'), 1);
      expect(LogicalDay.weekBit('2026-11-02'), 2);
      expect(LogicalDay.weekBit('2026-11-07'), 64);
    });
  });

  group('habit days', () {
    test('formatWeekdays names', () {
      expect(formatWeekdays(127), 'Every day');
      expect(formatWeekdays(62), 'Weekdays');
      expect(formatWeekdays(65), 'Weekends');
      expect(formatWeekdays(2 | 8 | 32), 'Mon, Wed, Fri');
    });
  });

  group('dailyScore', () {
    test('perfect day', () {
      expect(
        dailyScore(habitsDone: 3, habitsTotal: 3, topDone: 3, topTotal: 3, reels: 0, limit: 100),
        100,
      );
    });
    test('no habits or tasks: reels alone decide', () {
      expect(dailyScore(habitsDone: 0, habitsTotal: 0, topDone: 0, topTotal: 0, reels: 50, limit: 100), 50);
    });
    test('reels over the limit give zero for that part', () {
      expect(dailyScore(habitsDone: 0, habitsTotal: 0, topDone: 0, topTotal: 0, reels: 300, limit: 100), 0);
    });
  });

  group('moodFor', () {
    test('thresholds 0, 50, 100, 200', () {
      expect(moodFor(0), BrainMood.fresh);
      expect(moodFor(49), BrainMood.fresh);
      expect(moodFor(50), BrainMood.meh);
      expect(moodFor(100), BrainMood.melting);
      expect(moodFor(200), BrainMood.fried);
    });
  });

  group('history dates', () {
    test('day labels', () {
      expect(formatDayKey('2026-11-01', '2026-11-01'), 'Today');
      expect(formatDayKey('2026-10-31', '2026-11-01'), 'Yesterday');
      expect(formatDayKey('2026-10-27', '2026-11-01'), 'Tue 27 Oct');
      expect(formatDayKey('2025-12-30', '2026-01-02'), 'Tue 30 Dec 2025');
    });

    test('previous period sits right before the range', () {
      final range = LogicalDay.lastDays('2026-11-01', 7);
      final prev = LogicalDay.lastDays(LogicalDay.minusDays(range.first, 1), range.length);
      expect(prev.last, '2026-10-25');
      expect(prev.first, '2026-10-19');
      expect(prev.length, 7);
    });

    test('task reminder labels', () {
      final now = DateTime(2026, 11, 1, 10);
      expect(formatReminder(DateTime(2026, 11, 1, 18, 30), daily: false, now: now), 'Today 6:30 PM');
      expect(formatReminder(DateTime(2026, 11, 2, 9, 5), daily: false, now: now), 'Tomorrow 9:05 AM');
      expect(formatReminder(DateTime(2026, 11, 12, 9), daily: false, now: now), '12 Nov, 9:00 AM');
      expect(formatReminder(DateTime(2027, 1, 3, 0, 15), daily: false, now: now), '3 Jan 2027, 12:15 AM');
      expect(formatReminder(DateTime(2026, 10, 1, 7), daily: true, now: now), 'Daily 7:00 AM');
    });

    test('task info line labels', () {
      expect(formatClock('09:00', short: true), '9 AM');
      expect(formatClock('21:30', short: true), '9:30 PM');
      expect(formatEvery(30, '9:00', '21:00'), 'Every 30 min · 9 AM–9 PM');
      expect(formatEvery(90, '9:30', '18:00'), 'Every 1 h 30 min · 9:30 AM–6 PM');
      expect(daysBetween('2026-10-24', '2026-10-27'), 3);
      expect(daysBetween('2026-12-31', '2027-01-01'), 1);
      expect(formatTaskAge(0), 'Added today');
      expect(formatTaskAge(1), 'Added yesterday');
      expect(formatTaskAge(8), 'Open 8 days');
    });

    test('day ranges and inline day names', () {
      expect(formatDayRange('2026-12-12', '2026-12-18'), '12–18 Dec');
      expect(formatDayRange('2026-11-28', '2026-12-04'), '28 Nov–4 Dec');
      expect(formatDayRange('2026-12-28', '2027-01-03'), '28 Dec 2026–3 Jan 2027');
      expect(formatDayRange('2026-12-12', '2026-12-12'), '12 Dec');
      expect(formatDayKey('2026-12-07', '2026-12-06', inline: true), 'tomorrow');
      expect(formatDayKey('2026-12-07', '2026-12-06'), 'Tomorrow');
    });
  });

  group('Habit pauses', () {
    const pause = HabitPause(id: 1, from: '2026-12-10', to: '2026-12-12');
    const open = HabitPause(id: 2, from: '2026-12-20');
    const habit = Habit(
      id: 1,
      name: 'Walk',
      icon: 'spark',
      reminderTime: null,
      isActive: true,
      position: 0,
      pauses: [pause, open],
    );

    test('both ends are paused, the days around are due', () {
      expect(habit.dueOn('2026-12-09'), isTrue);
      expect(habit.dueOn('2026-12-10'), isFalse);
      expect(habit.dueOn('2026-12-12'), isFalse);
      expect(habit.dueOn('2026-12-13'), isTrue);
    });

    test('until resumed: paused from its first day on', () {
      expect(habit.dueOn('2026-12-19'), isTrue);
      expect(habit.dueOn('2027-03-01'), isFalse);
    });

    test('the open pause is the one on now or still to come', () {
      expect(habit.openPause('2026-12-11')?.id, 1);
      expect(habit.openPause('2026-12-15')?.id, 2);
    });

    test('a task is open from the later of added day and scheduled day', () {
      final t = Task(
        id: 1,
        title: 'x',
        isDone: false,
        isTop3: false,
        repeatDaily: false,
        createdAt: DateTime(2026, 12, 1, 10),
        doneAt: null,
        position: 0,
        startDay: '2026-12-04',
      );
      expect(t.daysOpen('2026-12-11', 4), 7);
    });
  });

  group('Moods and milestones', () {
    test('habits and top tasks lift the day mood, reels pull it down', () {
      expect(dayMood(reels: 120, habitsDone: 0, habitsTotal: 4, topDone: 0, topTotal: 3), BrainMood.melting);
      expect(dayMood(reels: 120, habitsDone: 2, habitsTotal: 4, topDone: 0, topTotal: 3), BrainMood.meh);
      expect(dayMood(reels: 120, habitsDone: 4, habitsTotal: 4, topDone: 3, topTotal: 3), BrainMood.fresh);
      expect(dayMood(reels: 10, habitsDone: 0, habitsTotal: 0, topDone: 0, topTotal: 0), BrainMood.fresh);
    });

    test('mascot mood follows the day', () {
      MascotMood m({int reels = 0, int done = 0, int total = 4, int hour = 14}) => mascotMoodFor(
            reels: reels,
            limit: 100,
            habitsDone: done,
            habitsTotal: total,
            topDone: 0,
            topTotal: 0,
            hour: hour,
          );
      expect(m(reels: 100), MascotMood.ew);
      expect(m(reels: 80), MascotMood.worried);
      expect(m(done: 4), MascotMood.cheering);
      expect(m(done: 2), MascotMood.happy);
      expect(m(hour: 6), MascotMood.sleepy);
      expect(m(), MascotMood.calm);
    });

    HabitStatus status(int streak, int total) => HabitStatus(
          habit: const Habit(id: 3, name: 'Walk', icon: 'spark', reminderTime: null, isActive: true, position: 0),
          doneToday: true,
          streak: streak,
          last7: const [true, true, true, true, true, true, true],
          totalDone: total,
        );

    test('only the highest new milestone shows; lower ones are marked seen', () {
      final r = newMilestones([status(22, 40)], {});
      expect(r.fresh.length, 1);
      expect(r.fresh.single.n, 21);
      expect(r.seen, {'3:s7', '3:s21'});
      expect(newMilestones([status(22, 40)], r.seen).fresh, isEmpty);
    });

    test('a lifetime milestone and its card text', () {
      final r = newMilestones([status(2, 50)], {});
      expect(milestoneText(r.fresh.single).title, '50 times');
      expect(milestoneText(const Milestone(habit: 'Walk', n: 7, streak: true)).title, '7 days in a row');
    });
  });

  group('Focus timer', () {
    test('every 4th session of the day earns a long break, 30 min at most', () {
      expect(breakMinutes(5, 0), 5);
      expect(breakMinutes(5, 3), 5);
      expect(breakMinutes(5, 4), 15);
      expect(breakMinutes(5, 5), 5);
      expect(breakMinutes(15, 8), 30);
    });

    test('the dial runs from 5 to 120 in steps of 5, and back again', () {
      expect(minutesAt(-1), 5);
      expect(minutesAt(0), 5);
      expect(minutesAt(1), 120);
      expect(minutesAt(2), 120);
      for (var m = minFocus; m <= maxFocus; m += focusStep) {
        expect(minutesAt(dialOf(m)), m);
      }
    });

    test('countdown text', () {
      expect(formatCountdown(const Duration(minutes: 25)), '25:00');
      expect(formatCountdown(const Duration(seconds: 9, milliseconds: 200)), '0:10');
      expect(formatCountdown(const Duration(hours: 1, minutes: 5, seconds: 3)), '1:05:03');
      expect(formatCountdown(Duration.zero), '0:00');
    });

    test('progress and time left stop at the end', () {
      final start = DateTime(2026, 12, 24, 21);
      final run = FocusRun(id: 1, isBreak: false, start: start, end: start.add(const Duration(minutes: 20)));
      expect(run.progress(start.add(const Duration(minutes: 5))), 0.25);
      expect(run.progress(start.add(const Duration(hours: 1))), 1);
      expect(run.left(start.add(const Duration(hours: 1))), Duration.zero);
    });
  });

  group('Library', () {
    Book book(int id, DateTime start, {int pages = 25, bool finished = true, String? title}) =>
        Book(id: id, start: start, planned: 25, pages: pages, finished: finished, title: title);

    test('a book is named after its task, or its time', () {
      expect(book(1, DateTime(2026, 12, 24, 19), title: 'Tax papers').name, 'Tax papers');
      expect(book(1, DateTime(2026, 12, 24, 19)).name, 'Thursday evening');
    });

    test('only finished sessions earn points, one for 5 minutes', () {
      expect(book(1, DateTime(2026, 12, 24)).points, 5);
      expect(book(1, DateTime(2026, 12, 24), pages: 12, finished: false).points, 0);
      expect(sessionPoints(9), 1);
    });

    test('rooms open in order and share out the books', () {
      expect(LibraryRoom.current(0), LibraryRoom.hall);
      expect(LibraryRoom.current(10), LibraryRoom.courtyard);
      expect(LibraryRoom.current(500), LibraryRoom.stars);
      final books = [for (var i = 0; i < 34; i++) book(i, DateTime(2026, 12, 24))];
      expect(LibraryRoom.hall.shelf(books).length, 10);
      expect(LibraryRoom.courtyard.shelf(books).length, 20);
      expect(LibraryRoom.swing.shelf(books).length, 4);
      expect(LibraryRoom.stars.shelf(books), isEmpty);
      expect(LibraryRoom.hall.line(9), '1 more book opens the next room');
      expect(LibraryRoom.courtyard.line(7), 'Opens with book 10. 3 to go.');
      expect(LibraryRoom.hall.readers(0), 1);
      expect(LibraryRoom.hall.readers(10), 3);
      expect(LibraryRoom.stars.readers(10), 0);
    });

    test('weeks run Monday to Sunday, the newest first; 2 AM still belongs to the day before', () {
      final weeks = bookWeeks([
        book(1, DateTime(2026, 12, 9, 20)),
        book(2, DateTime(2026, 12, 20, 20)),
        book(3, DateTime(2026, 12, 21, 2)), // Monday night: still Sunday the 20th
        book(4, DateTime(2026, 12, 21, 9)),
      ], '2026-12-24', 4);
      expect([for (final w in weeks) w.label], ['This week', 'Last week', '7–13 Dec']);
      expect([for (final w in weeks) w.books.length], [1, 2, 1]);
      expect(weeks[1].pages, 50);
    });

    test('daylight', () {
      expect(daylight(DateTime(2026, 12, 24, 12)), 1);
      expect(daylight(DateTime(2026, 12, 24, 23)), 0);
      expect(daylight(DateTime(2026, 12, 24, 6)), 0.5);
    });

    test('reels earned by focusing count for that day only', () {
      final today = LogicalDay.keyFor(DateTime.now(), 4);
      AppSettings s(String bonus) => AppSettings({'limit_reels': '100', 'limit_bonus': bonus});
      expect(s('$today:20').limitToday, 120);
      expect(s('2020-01-01:20').limitToday, 100);
      expect(s('').limitToday, 100);
    });
  });
}
