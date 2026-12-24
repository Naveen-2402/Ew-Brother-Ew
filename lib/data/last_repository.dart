import 'package:sqflite/sqflite.dart';

import '../core/native_bridge.dart';
import '../domain/days.dart';
import '../domain/last_time.dart';
import 'app_database.dart';
import 'repositories.dart';

/// The "Last time" page. Every change also writes the days to remind on (`remind_on`), which is
/// all the native side reads: when something is due is worked out only in [LastThing].
class LastRepository {
  LastRepository(this._db, this._bridge, this._signal);

  final AppDatabase _db;
  final NativeBridge _bridge;
  final DataSignal _signal;

  Future<List<LastThing>> all() async {
    final rows = await _db.db.query('last_things');
    final days = <int, List<String>>{};
    for (final r in await _db.db.query('last_times', orderBy: 'day DESC')) {
      (days[r['thing_id'] as int] ??= []).add(r['day'] as String);
    }
    return [
      for (final r in rows)
        LastThing(
          id: r['id'] as int,
          name: r['name'] as String,
          since: r['since'] as String,
          days: days[r['id'] as int] ?? const [],
          every: Every.read(r['every'] as String?),
          expires: r['expires'] as String?,
          note: r['note'] as String?,
          place: r['place'] as String?,
          remind: r['remind'] == 1,
        ),
    ];
  }

  /// Adds a thing, or changes [old]. [day]: when it was last done (null for things that only run
  /// out); on an old thing it puts its newest time right.
  Future<void> save(
    LastThing? old, {
    required String name,
    String? day,
    Every? every,
    String? expires,
    required String note,
    required String place,
    required String today,
  }) async {
    final row = {
      'name': name.trim(),
      'every': every?.text,
      'expires': expires,
      'note': orNull(note),
      'place': orNull(place),
    };
    final int id;
    if (old == null) {
      id = await _db.db.insert('last_things', {...row, 'since': today});
    } else {
      id = old.id;
      await _db.db.update('last_things', row, where: 'id = ?', whereArgs: [id]);
      if (day != null && old.last != null && day != old.last) await _removeDay(id, old.last!);
    }
    if (day != null) await _addDay(id, day);
    await _changed(id, today);
  }

  /// Done on [day], or renewed until [expires]. Returns how to take it back.
  Future<Future<void> Function()> did(LastThing t, String day, String today, {String? expires}) async {
    final fresh = !t.days.contains(day);
    if (fresh) await _addDay(t.id, day);
    if (expires != null) await _set(t.id, {'expires': expires});
    await _changed(t.id, today);
    return () async {
      if (fresh) await _removeDay(t.id, day);
      if (expires != null) await _set(t.id, {'expires': t.expires});
      await _changed(t.id, today);
    };
  }

  Future<void> setRemind(LastThing t, String today, {required bool on}) async {
    await _set(t.id, {'remind': on ? 1 : 0});
    await _changed(t.id, today);
  }

  Future<void> remove(int id) async {
    await _db.db.delete('last_times', where: 'thing_id = ?', whereArgs: [id]);
    await _db.db.delete('last_things', where: 'id = ?', whereArgs: [id]);
    _signal.bump();
    await _bridge.dataChanged();
  }

  Future<void> _set(int id, Map<String, Object?> row) =>
      _db.db.update('last_things', row, where: 'id = ?', whereArgs: [id]);

  Future<void> _addDay(int id, String day) =>
      _db.db.insert('last_times', {'thing_id': id, 'day': day}, conflictAlgorithm: ConflictAlgorithm.ignore);

  Future<void> _removeDay(int id, String day) =>
      _db.db.delete('last_times', where: 'thing_id = ? AND day = ?', whereArgs: [id, day]);

  /// Works out the reminders again; native plans them on dataChanged.
  Future<void> _changed(int id, String today) async {
    final t = (await all()).firstWhere((t) => t.id == id);
    await _set(id, {'remind_on': t.remind ? t.reminders(today).join(',') : null});
    _signal.bump();
    await _bridge.dataChanged();
  }
}
