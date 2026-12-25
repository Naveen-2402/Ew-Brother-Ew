import 'dart:convert';
import 'dart:math' show Random;

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../core/logical_day.dart';
import '../core/native_bridge.dart';
import '../domain/models.dart';
import 'app_database.dart';

/// Bumped after any data write so every view model can reload.
class DataSignal extends ChangeNotifier {
  void bump() => notifyListeners();
}

// ============================================================================ settings

class SettingsRepository {
  SettingsRepository(this._db, this._bridge);

  final AppDatabase _db;
  final NativeBridge _bridge;

  Future<AppSettings> load() async {
    final rows = await _db.db.query('settings');
    return AppSettings({for (final r in rows) r['key'] as String: r['value'] as String});
  }

  Future<void> set(Map<String, String> values) async {
    await setLocal(values);
    await _bridge.settingsChanged();
  }

  /// Like [set], without telling the native side: for keys only Flutter reads.
  Future<void> setLocal(Map<String, String> values) async {
    final batch = _db.db.batch();
    values.forEach((k, v) {
      batch.insert('settings', {'key': k, 'value': v}, conflictAlgorithm: ConflictAlgorithm.replace);
    });
    await batch.commit(noResult: true);
  }

  static String encodeList(List<String> list) => jsonEncode(list);
}

/// Typed text, trimmed; empty is stored as none.
String? orNull(String? v) {
  final t = v?.trim() ?? '';
  return t.isEmpty ? null : t;
}

// ============================================================================ reels

class ReelsRepository {
  ReelsRepository(this._db);

  final AppDatabase _db;

  Future<Map<String, ReelDay>> days(List<String> keys) async {
    if (keys.isEmpty) return {};
    final rows = await _db.db.query(
      'daily_stats',
      where: 'date >= ? AND date <= ?',
      whereArgs: [keys.first, keys.last],
    );
    final out = {for (final k in keys) k: ReelDay.empty(k)};
    for (final r in rows) {
      final date = r['date'] as String;
      final cur = out[date];
      if (cur == null) continue;
      final count = r['reel_count'] as int;
      final secs = r['reel_seconds'] as int;
      out[date] = ReelDay(
        date: date,
        instagram: cur.instagram + (r['app'] == 'instagram' ? count : 0),
        youtube: cur.youtube + (r['app'] == 'youtube' ? count : 0),
        seconds: cur.seconds + secs,
      );
    }
    return out;
  }

  Future<ReelDay> day(String key) async => (await days([key]))[key]!;
}

// ============================================================================ tasks

class TasksRepository {
  TasksRepository(this._db, this._bridge, this._signal, this._dayStart);

  final AppDatabase _db;
  final NativeBridge _bridge;
  final DataSignal _signal;

  /// Start of the current logical day (from AppController).
  final DateTime Function() _dayStart;

  static const maxTop = 3;

  Future<void> _changed() async {
    _signal.bump();
    await _bridge.dataChanged();
  }

  /// Repeat-daily tasks done before today become open again.
  Future<void> rollover(DateTime dayStart) => _db.db.rawUpdate(
        'UPDATE tasks SET is_done = 0, done_at = NULL '
        'WHERE repeat_daily = 1 AND is_done = 1 AND done_at < ?',
        [dayStart.millisecondsSinceEpoch],
      );

  /// SQL: the task's day has come (one "?" = today's day key). Same rule as Kotlin Store.STARTED.
  static const _started = '(start_day IS NULL OR start_day <= ?)';

  /// Open tasks in list order, tasks finished since [dayStart], and open tasks scheduled for a
  /// later day (soonest first). A scheduled task joins [open] by itself once its day comes.
  Future<({List<Task> open, List<Task> doneToday, List<Task> scheduled})> list(DateTime dayStart) async {
    final today = LogicalDay.format(dayStart); // dayStart is today's date at the reset hour
    final open = await _db.db.query(
      'tasks',
      where: 'is_done = 0 AND $_started',
      whereArgs: [today],
      orderBy: 'position ASC, id ASC',
    );
    final done = await _db.db.query(
      'tasks',
      where: 'is_done = 1 AND done_at >= ?',
      whereArgs: [dayStart.millisecondsSinceEpoch],
      orderBy: 'done_at DESC',
    );
    final later = await _db.db.query(
      'tasks',
      where: 'is_done = 0 AND start_day > ?',
      whereArgs: [today],
      orderBy: 'start_day ASC, position ASC, id ASC',
    );
    return (
      open: open.map(Task.fromRow).toList(),
      doneToday: done.map(Task.fromRow).toList(),
      scheduled: later.map(Task.fromRow).toList(),
    );
  }

  /// Repeat-daily tasks in [ids]: how many days in a row each was done, counting back from
  /// yesterday (today is still open). Only runs of 2 days or more are returned.
  Future<Map<int, int>> dailyRuns(List<int> ids, String today, int resetHour) async {
    if (ids.isEmpty) return const {};
    final since = LogicalDay.startOf(LogicalDay.minusDays(today, 366), resetHour);
    final rows = await _db.db.rawQuery(
      'SELECT task_id, done_at FROM task_log WHERE done_at >= ? AND task_id IN (${List.filled(ids.length, '?').join(', ')})',
      [since.millisecondsSinceEpoch, ...ids],
    );
    final done = <int, Set<String>>{};
    for (final r in rows) {
      final day = LogicalDay.keyFor(DateTime.fromMillisecondsSinceEpoch(r['done_at'] as int), resetHour);
      (done[r['task_id'] as int] ??= {}).add(day);
    }
    final runs = <int, int>{};
    done.forEach((id, days) {
      var n = 0;
      while (days.contains(LogicalDay.minusDays(today, n + 1))) {
        n++;
      }
      if (n >= 2) runs[id] = n;
    });
    return runs;
  }

  /// Old-task review: tasks set aside for today ("Not now", or put on today's list), as
  /// "yyyy-MM-dd:3,8". Written straight to the settings table, like game scores, so it doesn't
  /// wake the counter service; another day's value means none.
  static const _reviewSkipKey = 'task_review_skip';

  Future<Set<int>> reviewSkipped(String today) async {
    final rows = await _db.db.query('settings', columns: ['value'], where: 'key = ?', whereArgs: [_reviewSkipKey]);
    final v = rows.isEmpty ? '' : (rows.first['value'] as String? ?? '');
    final parts = v.split(':');
    if (parts.length != 2 || parts.first != today) return {};
    return {for (final id in parts.last.split(',')) ?int.tryParse(id)};
  }

  Future<void> skipReview(int id, String today) async {
    final ids = {...await reviewSkipped(today), id};
    await _db.db.insert(
      'settings',
      {'key': _reviewSkipKey, 'value': '$today:${ids.join(',')}'},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _signal.bump(); // Today's review card recounts; nothing native to tell
  }

  /// Returns false if a star was requested but 3 tasks are already starred
  /// (the task is still added, unstarred). [startDay]: "Schedule for later" day key, or null.
  Future<bool> add(
    String title, {
    bool repeatDaily = false,
    bool top = false,
    DateTime? remindAt,
    TaskRepeat? repeat,
    String? startDay,
    String? description,
    String? link,
  }) async {
    final t = title.trim();
    if (t.isEmpty) return true;
    final r = await _db.db.rawQuery('SELECT COALESCE(MAX(position), 0) + 1 AS p FROM tasks');
    var makeTop = top;
    if (makeTop) {
      makeTop = await _topCount() < maxTop;
    }
    await _db.db.insert('tasks', {
      'title': t,
      'is_done': 0,
      'is_top3': makeTop ? 1 : 0,
      'repeat_daily': repeatDaily ? 1 : 0,
      'created_at': DateTime.now().millisecondsSinceEpoch,
      'position': r.first['p'] as int,
      'remind_at': remindAt?.millisecondsSinceEpoch,
      ...TaskRepeat.row(remindAt != null ? repeat : null),
      'start_day': startDay,
      'description': orNull(description),
      'link': orNull(link),
    });
    await _changed();
    return makeTop == top;
  }

  /// Starred tasks for today: open ones plus ones finished today, so the cap is 3 per day.
  /// Scheduled tasks can't be starred (the form turns the star off), so they never count.
  Future<int> _topCount() async {
    final start = _dayStart();
    final r = await _db.db.rawQuery(
      'SELECT COUNT(*) AS c FROM tasks WHERE is_top3 = 1 AND (is_done = 0 OR done_at >= ?) AND $_started',
      [start.millisecondsSinceEpoch, LogicalDay.format(start)],
    );
    return r.first['c'] as int;
  }

  Future<void> setDone(int id, bool done) async {
    if (!done) {
      // Un-ticking: forget this completion in history (the trigger logged it on tick).
      await _db.db.rawDelete(
        'DELETE FROM task_log WHERE task_id = ? AND done_at = (SELECT done_at FROM tasks WHERE id = ?)',
        [id, id],
      );
    }
    await _db.db.update(
      'tasks',
      {'is_done': done ? 1 : 0, 'done_at': done ? DateTime.now().millisecondsSinceEpoch : null},
      where: 'id = ?',
      whereArgs: [id],
    );
    await _changed();
  }

  /// Returns false when 3 tasks are already starred.
  Future<bool> setTop(int id, bool top) async {
    if (top && await _topCount() >= maxTop) return false;
    await _db.db.update('tasks', {'is_top3': top ? 1 : 0}, where: 'id = ?', whereArgs: [id]);
    await _changed();
    return true;
  }

  Future<void> update(Task t) async {
    await _db.db.update('tasks', t.toRow(), where: 'id = ?', whereArgs: [t.id]);
    await _changed();
  }

  /// Edit sheet: only the fields the sheet shows. Done state, order and star are left alone,
  /// so a tick made meanwhile (e.g. from a notification) is never undone by saving.
  Future<void> edit(
    int id, {
    required String title,
    required bool repeatDaily,
    DateTime? remindAt,
    TaskRepeat? repeat,
    String? startDay,
    String? description,
    String? link,
  }) async {
    final t = title.trim();
    if (t.isEmpty) return;
    await _db.db.update(
      'tasks',
      {
        'title': t,
        'repeat_daily': repeatDaily ? 1 : 0,
        'remind_at': remindAt?.millisecondsSinceEpoch,
        ...TaskRepeat.row(remindAt != null ? repeat : null),
        'start_day': startDay,
        'description': orNull(description),
        'link': orNull(link),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    await _changed();
  }

  /// "Later" in the old-task review: it waits under Scheduled until [day] (stars are for today).
  Future<void> setStartDay(int id, String day) async {
    await _db.db.update('tasks', {'start_day': day, 'is_top3': 0}, where: 'id = ?', whereArgs: [id]);
    await _changed();
  }

  Future<void> delete(int id) async {
    await _db.db.delete('tasks', where: 'id = ?', whereArgs: [id]);
    await _changed();
  }

  /// Undo for delete: puts the exact row back.
  Future<void> restore(Task t) async {
    await _db.db.insert('tasks', t.toRow(), conflictAlgorithm: ConflictAlgorithm.replace);
    await _changed();
  }

  Future<void> reorder(List<int> idsInOrder) async {
    final batch = _db.db.batch();
    for (var i = 0; i < idsInOrder.length; i++) {
      batch.update('tasks', {'position': i}, where: 'id = ?', whereArgs: [idsInOrder[i]]);
    }
    await batch.commit(noResult: true);
    await _changed();
  }
}

// ============================================================================ habits

/// A task reminder repeating every [every] minutes until [until] ("HH:mm"), daily until done.
class TaskRepeat {
  const TaskRepeat(this.every, this.until);

  final int every;
  final String until;

  /// Columns for [r]; null clears them (a single reminder).
  static Map<String, Object?> row(TaskRepeat? r) => {'remind_every': r?.every ?? 0, 'remind_until': r?.until};
}

/// How often a habit is done and reminded. [reminder] is the single reminder time, or the
/// start of the range when [every] > 0 (minutes) and [until] is set.
class HabitPlan {
  const HabitPlan({
    this.target = 1,
    this.reminder,
    this.every = 0,
    this.until,
    this.days = Habit.everyDay,
    this.why = '',
    this.plant,
  });

  final int target;
  final String? reminder;
  final int every;
  final String? until;

  /// Weekday bits ([Habit.days]); the editor never saves 0.
  final int days;

  /// [Habit.why] as typed; trimmed, empty is stored as none.
  final String why;

  /// null = one of them at random, picked when it's saved.
  final PlantForm? plant;

  bool get interval => reminder != null && every > 0 && until != null;

  Map<String, Object?> toRow() => {
        'target': target.clamp(1, 99),
        'days': (days & Habit.everyDay) == 0 ? Habit.everyDay : days & Habit.everyDay,
        'reminder_time': reminder,
        'remind_every': interval ? every : 0,
        'remind_until': interval ? until : null,
        'why': orNull(why),
        'plant': (plant ?? PlantForm.values[Random().nextInt(PlantForm.values.length)]).index,
      };
}

class HabitsRepository {
  HabitsRepository(this._db, this._bridge, this._signal);

  final AppDatabase _db;
  final NativeBridge _bridge;
  final DataSignal _signal;

  Future<void> _changed() async {
    _signal.bump();
    await _bridge.dataChanged();
  }

  /// Every habit's pauses, oldest first.
  Future<Map<int, List<HabitPause>>> _pauses() async {
    final rows = await _db.db.query('habit_pauses', orderBy: 'from_day ASC, id ASC');
    final out = <int, List<HabitPause>>{};
    for (final r in rows) {
      (out[r['habit_id'] as int] ??= []).add(HabitPause.fromRow(r));
    }
    return out;
  }

  Future<List<HabitStatus>> statuses(String today) async {
    final pauses = await _pauses();
    final habits = (await _db.db.query('habits', where: 'is_active = 1', orderBy: 'position ASC, id ASC'))
        .map((r) => Habit.fromRow(r, pauses: pauses[r['id'] as int] ?? const []))
        .toList();
    if (habits.isEmpty) return [];
    // 400 days is plenty for streaks and keeps the query small.
    final since = LogicalDay.minusDays(today, 400);
    final logs = await _db.db.query(
      'habit_logs',
      columns: ['habit_id', 'date'],
      where: 'done = 1 AND date >= ?',
      whereArgs: [since],
    );
    final doneDays = <int, Set<String>>{};
    for (final l in logs) {
      doneDays.putIfAbsent(l['habit_id'] as int, () => <String>{}).add(l['date'] as String);
    }
    final todayRows = await _db.db.query(
      'habit_logs',
      columns: ['habit_id', 'count'],
      where: 'date = ?',
      whereArgs: [today],
    );
    final counts = {for (final r in todayRows) r['habit_id'] as int: (r['count'] as int?) ?? 0};
    final totals = await _db.db.rawQuery(
      'SELECT habit_id, COUNT(*) AS c FROM habit_logs WHERE done = 1 GROUP BY habit_id',
    );
    final totalDone = {for (final r in totals) r['habit_id'] as int: r['c'] as int};
    final week = LogicalDay.lastDays(today, 7);
    final month = LogicalDay.lastDays(today, 30);
    final todayDate = LogicalDay.parse(today);
    // This calendar week, Monday to Sunday.
    final monday = LogicalDay.minusDays(today, todayDate.weekday - 1);
    final thisWeek = [for (var i = 0; i < 7; i++) LogicalDay.minusDays(monday, -i)];
    final out = <HabitStatus>[];
    for (final h in habits) {
      final days = doneDays[h.id] ?? const <String>{};
      // Days the habit existed within the last 30 (a habit made yesterday has 2, not 30).
      final created = h.createdAt;
      final age = created == null
          ? 30
          : todayDate.difference(DateTime(created.year, created.month, created.day)).inDays + 1;
      // Of those, the ones it was due (or done anyway), so rest days don't lower the rate.
      final counted = month.skip(30 - age.clamp(1, 30)).where((d) => h.dueOn(d) || days.contains(d));
      // This week's due days, from the day it was made.
      final made = created == null ? '' : LogicalDay.format(created);
      final weekDue = thisWeek.where((d) => d.compareTo(made) >= 0 && h.dueOn(d)).toList();
      out.add(HabitStatus(
        habit: h,
        doneToday: days.contains(today),
        streak: _streak(days, today, h),
        last7: [for (final d in week) days.contains(d)],
        dueToday: h.dueOn(today),
        due7: [for (final d in week) h.dueOn(d)],
        count: counts[h.id] ?? 0,
        bestStreak: _best(days, today, h),
        doneLast30: month.where(days.contains).length,
        daysLast30: counted.length.clamp(1, 30),
        totalDone: totalDone[h.id] ?? 0,
        doneDays: days,
        weekDone: weekDue.where(days.contains).length,
        weekDue: weekDue.length,
        weekLeft: weekDue.where((d) => d.compareTo(today) >= 0 && !days.contains(d)).length,
      ));
    }
    return out;
  }

  /// Pause [habitId] from [from] (today or later) to [to] (both included; null = until resumed).
  /// [id]: the open pause being changed, else a new one.
  Future<void> savePause(int habitId, {int? id, required String from, String? to}) async {
    final row = {'habit_id': habitId, 'from_day': from, 'to_day': to};
    if (id == null) {
      await _db.db.insert('habit_pauses', row);
    } else {
      await _db.db.update('habit_pauses', row, where: 'id = ?', whereArgs: [id]);
    }
    await _changed();
  }

  /// Due again from [day] (today or tomorrow). A pause that hadn't started by then is dropped;
  /// the paused days before it stay, so the streak keeps holding over them.
  Future<void> resume(HabitPause p, String day) async {
    if (p.from.compareTo(day) >= 0) {
      await _db.db.delete('habit_pauses', where: 'id = ?', whereArgs: [p.id]);
    } else {
      await _db.db.update('habit_pauses', {'to_day': LogicalDay.minusDays(day, 1)}, where: 'id = ?', whereArgs: [p.id]);
    }
    await _changed();
  }

  /// Longest run of done days. Rest days in between neither break nor add to a run
  /// (a habit done on a rest day still counts).
  static int _best(Set<String> days, String today, Habit h) {
    if (days.isEmpty) return 0;
    var day = days.reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
    var best = 0;
    var run = 0;
    while (day.compareTo(today) <= 0) {
      if (days.contains(day)) {
        run++;
        if (run > best) best = run;
      } else if (day != today && h.dueOn(day)) {
        run = 0;
      }
      day = LogicalDay.minusDays(day, -1);
    }
    return best;
  }

  /// Done days back from today, skipping rest days; today not ticked yet doesn't break it.
  /// Stops at the first missed due day (at most the 400 days of logs loaded).
  static int _streak(Set<String> days, String today, Habit h) {
    var n = 0;
    var day = today;
    for (var i = 0; i < 400; i++) {
      if (days.contains(day)) {
        n++;
      } else if (day != today && h.dueOn(day)) {
        break;
      }
      day = LogicalDay.minusDays(day, 1);
    }
    return n;
  }

  /// Plain habit: done or not. Done sets the count to the target, undone to 0.
  Future<void> setDone(int habitId, String day, bool done) async {
    await _db.db.rawInsert(
      'INSERT OR REPLACE INTO habit_logs(habit_id, date, done, count) '
      'SELECT id, ?, ?, CASE WHEN ? = 1 THEN target ELSE 0 END FROM habits WHERE id = ?',
      [day, done ? 1 : 0, done ? 1 : 0, habitId],
    );
    await _changed();
  }

  /// Several times a day: one more (or one less). Done once the count reaches the target,
  /// however the ticks were spread over the day, so the streak only needs the total.
  Future<void> addCount(int habitId, String day, int delta) async {
    await _db.db.transaction((txn) async {
      final h = await txn.query('habits', columns: ['target'], where: 'id = ?', whereArgs: [habitId]);
      if (h.isEmpty) return;
      final target = ((h.first['target'] as int?) ?? 1).clamp(1, 99);
      final cur = await txn.query(
        'habit_logs',
        columns: ['count'],
        where: 'habit_id = ? AND date = ?',
        whereArgs: [habitId, day],
      );
      final now = cur.isEmpty ? 0 : ((cur.first['count'] as int?) ?? 0);
      final next = (now + delta).clamp(0, 999);
      await txn.insert(
        'habit_logs',
        {'habit_id': habitId, 'date': day, 'done': next >= target ? 1 : 0, 'count': next},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
    await _changed();
  }

  Future<void> add(String name, String icon, HabitPlan plan) async {
    final n = name.trim();
    if (n.isEmpty) return;
    final r = await _db.db.rawQuery('SELECT COALESCE(MAX(position), 0) + 1 AS p FROM habits');
    await _db.db.insert('habits', {
      'name': n,
      'icon': icon,
      ...plan.toRow(),
      'is_active': 1,
      'created_at': DateTime.now().millisecondsSinceEpoch,
      'position': r.first['p'] as int,
    });
    await _changed();
  }

  /// A changed target re-decides today only; past days keep what they were, so streaks hold.
  Future<void> update(int id, String name, String icon, HabitPlan plan, {required String today}) async {
    await _db.db.transaction((txn) async {
      await txn.update(
        'habits',
        {'name': name.trim(), 'icon': icon, ...plan.toRow()},
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.rawUpdate(
        'UPDATE habit_logs SET done = CASE WHEN count >= ? THEN 1 ELSE 0 END WHERE habit_id = ? AND date = ?',
        [plan.target.clamp(1, 99), id, today],
      );
    });
    await _changed();
  }

  Future<void> delete(int id) async {
    await _db.db.transaction((txn) async {
      await txn.delete('habit_logs', where: 'habit_id = ?', whereArgs: [id]);
      await txn.delete('alerts', where: 'habit_id = ?', whereArgs: [id]);
      await txn.delete('habit_pauses', where: 'habit_id = ?', whereArgs: [id]);
      await txn.delete('habits', where: 'id = ?', whereArgs: [id]);
    });
    await _changed();
  }

  /// Done ticks per day for [days] (all habits).
  Future<Map<String, int>> doneCounts(List<String> days) async {
    if (days.isEmpty) return {};
    final rows = await _db.db.rawQuery(
      'SELECT date, COUNT(*) AS c FROM habit_logs WHERE done = 1 AND date >= ? AND date <= ? GROUP BY date',
      [days.first, days.last],
    );
    return {for (final r in rows) r['date'] as String: r['c'] as int};
  }
}

// ============================================================================ alerts

/// Alerts (Today > Alerts). Native rings them (AlarmScheduler, Notifier.postAlert)
/// and removes them when answered; a task's alert stays through delete and undo, and is
/// dropped when due if the task is gone.
class AlertsRepository {
  AlertsRepository(this._db, this._bridge, this._signal);

  final AppDatabase _db;
  final NativeBridge _bridge;
  final DataSignal _signal;

  static const _title = 'COALESCE(t.title, h.name, a.text)';

  /// Waiting to ring, soonest first. Ones whose task or habit is gone are left out.
  Future<List<Alert>> upcoming() async {
    final rows = await _db.db.rawQuery(
      'SELECT a.id, a.ring_at, a.task_id, a.habit_id, $_title AS title FROM alerts a '
      'LEFT JOIN tasks t ON t.id = a.task_id LEFT JOIN habits h ON h.id = a.habit_id '
      'WHERE a.fired = 0 AND $_title IS NOT NULL ORDER BY a.ring_at, a.id',
    );
    return [
      for (final r in rows)
        Alert(
          id: r['id'] as int,
          at: DateTime.fromMillisecondsSinceEpoch(r['ring_at'] as int),
          title: r['title'] as String,
          taskId: r['task_id'] as int?,
          habitId: r['habit_id'] as int?,
        ),
    ];
  }

  /// One of [taskId], [habitId] or [text]. No [look]: one at random.
  Future<void> add(DateTime at, {int? taskId, int? habitId, String? text, AlertLook? look}) async {
    await _db.db.insert('alerts', {
      'ring_at': at.millisecondsSinceEpoch,
      'task_id': taskId,
      'habit_id': habitId,
      'text': text?.trim(),
      'look': (look ?? AlertLook.values[Random().nextInt(AlertLook.values.length)]).index,
    });
    await _changed();
  }

  Future<void> delete(int id) async {
    await _db.db.delete('alerts', where: 'id = ?', whereArgs: [id]);
    await _changed();
  }

  /// Native reschedules on dataChanged.
  Future<void> _changed() async {
    _signal.bump();
    await _bridge.dataChanged();
  }
}

// ============================================================================ usage

class UsageRepository {
  UsageRepository(this._db, this._bridge);

  final AppDatabase _db;
  final NativeBridge _bridge;

  static const _reelPackages = {
    'com.instagram.android': 'instagram',
    'com.google.android.youtube': 'youtube',
  };

  /// Reads screen time for one logical day from Android and stores it.
  Future<void> refreshDay(String day, int resetHour, {DateTime? until}) async {
    final start = LogicalDay.startOf(day, resetHour);
    final end = until ?? start.add(const Duration(days: 1));
    final list = await _bridge.usage(start, end);
    if (list.isEmpty) return; // no usage access, or nothing recorded: keep what we have
    await _db.db.transaction((txn) async {
      await txn.delete('app_usage', where: 'date = ?', whereArgs: [day]);
      for (final e in list) {
        await txn.insert('app_usage', {
          'date': day,
          'package_name': e.package,
          'app_label': e.label,
          'seconds': e.seconds,
        });
        final app = _reelPackages[e.package];
        if (app != null) {
          await txn.rawInsert('INSERT OR IGNORE INTO daily_stats(date, app) VALUES (?, ?)', [day, app]);
          await txn.rawUpdate(
            'UPDATE daily_stats SET screen_seconds = ? WHERE date = ? AND app = ?',
            [e.seconds, day, app],
          );
        }
      }
    });
  }

  /// Fills past days that have no stored usage yet (Android keeps a few days of events).
  Future<void> backfill(List<String> pastDays, int resetHour) async {
    if (pastDays.isEmpty) return;
    final rows = await _db.db.rawQuery(
      'SELECT DISTINCT date FROM app_usage WHERE date >= ? AND date <= ?',
      [pastDays.first, pastDays.last],
    );
    final have = {for (final r in rows) r['date'] as String};
    for (final d in pastDays) {
      if (!have.contains(d)) await refreshDay(d, resetHour);
    }
  }

  Future<List<AppUsageEntry>> top(String day, int limit) async {
    final rows = await _db.db.query(
      'app_usage',
      where: 'date = ?',
      whereArgs: [day],
      orderBy: 'seconds DESC',
      limit: limit,
    );
    return [
      for (final r in rows)
        AppUsageEntry(
          package: r['package_name'] as String,
          label: r['app_label'] as String,
          seconds: r['seconds'] as int,
        ),
    ];
  }

  Future<Map<String, int>> totals(List<String> days) async {
    if (days.isEmpty) return {};
    final rows = await _db.db.rawQuery(
      'SELECT date, SUM(seconds) AS s FROM app_usage WHERE date >= ? AND date <= ? GROUP BY date',
      [days.first, days.last],
    );
    return {for (final r in rows) r['date'] as String: (r['s'] as num).toInt()};
  }
}

// ============================================================================ history

/// Everything known about one past day.
class DayRecord {
  const DayRecord({
    required this.date,
    required this.reels,
    required this.screenSeconds,
    required this.habitsDone,
    required this.habitsTotal,
    required this.tasksDone,
    required this.focusSeconds,
  });

  final String date;
  final ReelDay reels;
  final int screenSeconds;
  final int habitsDone;

  /// Habits that existed and were due on that day (still active ones only; deleted habits
  /// are gone; days use each habit's current weekdays; paused days left out).
  final int habitsTotal;
  final int tasksDone;

  /// Time in focus sessions, given-up ones included.
  final int focusSeconds;
}

/// Read-only queries over any date range for the Stats/history screen.
class HistoryRepository {
  HistoryRepository(this._db, this._reels, this._usage, this._habits);

  final AppDatabase _db;
  final ReelsRepository _reels;
  final UsageRepository _usage;
  final HabitsRepository _habits;

  /// [days] oldest first, consecutive.
  Future<List<DayRecord>> range(List<String> days, int resetHour) async {
    if (days.isEmpty) return const [];
    final reels = await _reels.days(days);
    final screen = await _usage.totals(days);
    final habitsDone = await _habits.doneCounts(days);
    final tasks = await _tasksDone(days, resetHour);
    final focus = await _focusSeconds(days, resetHour);
    final pauses = await _habits._pauses();
    final habits = (await _db.db.query('habits', where: 'is_active = 1'))
        .map((r) => Habit.fromRow(r, pauses: pauses[r['id'] as int] ?? const []))
        .toList();
    return [
      for (final d in days)
        DayRecord(
          date: d,
          reels: reels[d]!,
          screenSeconds: screen[d] ?? 0,
          habitsDone: habitsDone[d] ?? 0,
          habitsTotal: () {
            final end = LogicalDay.startOf(d, resetHour).add(const Duration(days: 1));
            return habits.where((h) => (h.createdAt?.isBefore(end) ?? true) && h.dueOn(d)).length;
          }(),
          tasksDone: tasks[d] ?? 0,
          focusSeconds: focus[d] ?? 0,
        ),
    ];
  }

  Future<Map<String, int>> _tasksDone(List<String> days, int resetHour) async {
    final start = LogicalDay.startOf(days.first, resetHour).millisecondsSinceEpoch;
    final end = LogicalDay.startOf(days.last, resetHour).add(const Duration(days: 1)).millisecondsSinceEpoch;
    final rows = await _db.db.query(
      'task_log',
      columns: ['done_at'],
      where: 'done_at >= ? AND done_at < ?',
      whereArgs: [start, end],
    );
    final out = <String, int>{};
    for (final r in rows) {
      final key = LogicalDay.keyFor(DateTime.fromMillisecondsSinceEpoch(r['done_at'] as int), resetHour);
      out[key] = (out[key] ?? 0) + 1;
    }
    return out;
  }

  /// A focus session belongs to the day it started on.
  Future<Map<String, int>> _focusSeconds(List<String> days, int resetHour) async {
    final start = LogicalDay.startOf(days.first, resetHour).millisecondsSinceEpoch;
    final end = LogicalDay.startOf(days.last, resetHour).add(const Duration(days: 1)).millisecondsSinceEpoch;
    final rows = await _db.db.query(
      'focus_log',
      columns: ['started_at', 'minutes'],
      where: 'kind = 0 AND started_at >= ? AND started_at < ?',
      whereArgs: [start, end],
    );
    final out = <String, int>{};
    for (final r in rows) {
      final key = LogicalDay.keyFor(DateTime.fromMillisecondsSinceEpoch(r['started_at'] as int), resetHour);
      out[key] = (out[key] ?? 0) + (r['minutes'] as int) * 60;
    }
    return out;
  }

  /// Most used apps summed over the range.
  Future<List<AppUsageEntry>> topApps(List<String> days, int limit) async {
    if (days.isEmpty) return const [];
    final rows = await _db.db.rawQuery(
      'SELECT package_name, MAX(app_label) AS label, SUM(seconds) AS s FROM app_usage '
      'WHERE date >= ? AND date <= ? GROUP BY package_name ORDER BY s DESC LIMIT ?',
      [days.first, days.last, limit],
    );
    return [
      for (final r in rows)
        AppUsageEntry(
          package: r['package_name'] as String,
          label: r['label'] as String,
          seconds: (r['s'] as num).toInt(),
        ),
    ];
  }

  /// Names of habits ticked on [day].
  Future<List<String>> habitsOn(String day) async {
    final rows = await _db.db.rawQuery(
      'SELECT h.name FROM habit_logs l JOIN habits h ON h.id = l.habit_id '
      'WHERE l.date = ? AND l.done = 1 ORDER BY h.position, h.id',
      [day],
    );
    return [for (final r in rows) r['name'] as String];
  }

  /// Titles of tasks finished on [day].
  Future<List<String>> tasksOn(String day, int resetHour) async {
    final start = LogicalDay.startOf(day, resetHour);
    final rows = await _db.db.query(
      'task_log',
      columns: ['title'],
      where: 'done_at >= ? AND done_at < ?',
      whereArgs: [start.millisecondsSinceEpoch, start.add(const Duration(days: 1)).millisecondsSinceEpoch],
      orderBy: 'done_at ASC',
    );
    return [for (final r in rows) r['title'] as String];
  }

  /// First day the app actually tracked something (a reel, a habit tick, a finished task or a focus session).
  /// Screen-time backfill rows from before install don't count, so averages aren't diluted.
  Future<String?> firstDay(int resetHour) async {
    final r = await _db.db.rawQuery(
      'SELECT MIN(d) AS d FROM ('
      'SELECT MIN(date) AS d FROM daily_stats WHERE reel_count > 0 '
      'UNION ALL SELECT MIN(date) FROM reel_events '
      'UNION ALL SELECT MIN(date) FROM habit_logs WHERE done = 1)',
    );
    var first = r.first['d'] as String?;
    final t = await _db.db.rawQuery(
      'SELECT MIN(t) AS t FROM (SELECT MIN(done_at) AS t FROM task_log '
      'UNION ALL SELECT MIN(started_at) FROM focus_log WHERE kind = 0 AND state > 0)',
    );
    final ms = t.first['t'] as int?;
    if (ms != null) {
      final k = LogicalDay.keyFor(DateTime.fromMillisecondsSinceEpoch(ms), resetHour);
      if (first == null || k.compareTo(first) < 0) first = k;
    }
    return first;
  }

  /// First day with stored screen time (Android keeps about a week from before install).
  Future<String?> firstUsageDay() async {
    final r = await _db.db.rawQuery('SELECT MIN(date) AS d FROM app_usage');
    return r.first['d'] as String?;
  }
}
