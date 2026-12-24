import '../domain/focus.dart';
import '../domain/library.dart';
import 'app_database.dart';
import 'settings_keys.dart';

/// Reads the focus timer's sessions. Only the native side writes them (notify/FocusTimer.kt):
/// it owns the end alarm, and the timer must run with the app closed.
class FocusRepository {
  FocusRepository(this._db);

  final AppDatabase _db;

  static DateTime _time(Object? ms) => DateTime.fromMillisecondsSinceEpoch(ms! as int);

  Future<FocusRun?> running() async {
    final rows = await _db.db.query('focus_log', where: 'state = 0', orderBy: 'id DESC', limit: 1);
    if (rows.isEmpty) return null;
    final r = rows.first;
    return FocusRun(
      id: r['id'] as int,
      isBreak: r['kind'] == 1,
      start: _time(r['started_at']),
      end: _time(r['ends_at']),
      taskTitle: r['title'] as String?,
    );
  }

  static Book _book(Map<String, Object?> r) => Book(
        id: r['id'] as int,
        start: _time(r['started_at']),
        planned: _time(r['ends_at']).difference(_time(r['started_at'])).inMinutes,
        pages: r['minutes'] as int,
        finished: r['state'] == 1,
        title: r['title'] as String?,
        taskId: r['task_id'] as int?,
      );

  /// Every session as a book, oldest first.
  Future<List<Book>> books() async {
    final rows = await _db.db.query('focus_log', where: 'kind = 0 AND state > 0 AND minutes > 0', orderBy: 'id');
    return [for (final r in rows) _book(r)];
  }

  /// The newest session, if it was finished (not given up) after [since] and not answered yet.
  Future<Book?> justFinished(DateTime since) async {
    final rows = await _db.db.query(
      'focus_log',
      where: 'kind = 0 AND id > COALESCE((SELECT CAST(value AS INTEGER) FROM settings WHERE key = ?), 0)',
      whereArgs: [SettingsKeys.timerSeen],
      orderBy: 'id DESC',
      limit: 1,
    );
    if (rows.isEmpty || rows.first['state'] != 1 || _time(rows.first['ends_at']).isBefore(since)) return null;
    return _book(rows.first);
  }

  Future<FocusDay> day(DateTime dayStart) async {
    final rows = await _db.db.rawQuery(
      'SELECT COALESCE(SUM(state = 1), 0) AS n, COALESCE(SUM(minutes), 0) AS m FROM focus_log '
      'WHERE kind = 0 AND state > 0 AND started_at >= ?',
      [dayStart.millisecondsSinceEpoch],
    );
    return (sessions: rows.first['n'] as int, minutes: rows.first['m'] as int);
  }

  /// Minutes focused on each task so far (tasks without any are left out).
  Future<Map<int, int>> perTask() async {
    final rows = await _db.db.rawQuery(
      'SELECT task_id, SUM(minutes) AS m FROM focus_log WHERE kind = 0 AND task_id IS NOT NULL '
      'GROUP BY task_id HAVING m > 0',
    );
    return {for (final r in rows) r['task_id'] as int: r['m'] as int};
  }
}
