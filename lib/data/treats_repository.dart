import '../domain/library.dart';
import 'app_database.dart';
import 'repositories.dart';

/// The user's own rewards and what they took. Points themselves aren't stored: they are earned
/// minutes and milestones minus the prices in treat_log, so they can't drift.
class TreatsRepository {
  TreatsRepository(this._db, this._signal);

  final AppDatabase _db;
  final DataSignal _signal;

  Future<List<Treat>> treats() async {
    final rows = await _db.db.query('treats', orderBy: 'price, id');
    return [
      for (final r in rows) Treat(id: r['id'] as int, title: r['title'] as String, price: r['price'] as int),
    ];
  }

  /// The last ones taken, newest first.
  Future<List<TakenTreat>> taken() async {
    final rows = await _db.db.query('treat_log', orderBy: 'id DESC', limit: 20);
    return [
      for (final r in rows)
        TakenTreat(
          title: r['title'] as String,
          price: r['price'] as int,
          at: DateTime.fromMillisecondsSinceEpoch(r['taken_at'] as int),
        ),
    ];
  }

  /// Points left to spend. [milestones]: habit milestones reached so far. Sessions count as in
  /// sessionPoints (domain/library.dart).
  Future<int> points(int milestones) async {
    final rows = await _db.db.rawQuery(
      'SELECT (SELECT COALESCE(SUM(minutes / 5), 0) FROM focus_log WHERE kind = 0 AND state = 1) '
      '- (SELECT COALESCE(SUM(price), 0) FROM treat_log) AS p',
    );
    return (rows.first['p'] as int) + milestones * milestonePoints;
  }

  /// Adds a treat, or changes the one with [id].
  Future<void> save(String title, int price, {int? id}) async {
    final row = {'title': title, 'price': price};
    if (id == null) {
      await _db.db.insert('treats', row);
    } else {
      await _db.db.update('treats', row, where: 'id = ?', whereArgs: [id]);
    }
    _signal.bump();
  }

  Future<void> remove(int id) async {
    await _db.db.delete('treats', where: 'id = ?', whereArgs: [id]);
    _signal.bump();
  }

  /// Takes one and returns its row in the log, for [undo].
  Future<int> take(Treat t) async {
    final id = await _db.db.insert('treat_log', {
      'title': t.title,
      'price': t.price,
      'taken_at': DateTime.now().millisecondsSinceEpoch,
    });
    _signal.bump();
    return id;
  }

  Future<void> undo(int logId) async {
    await _db.db.delete('treat_log', where: 'id = ?', whereArgs: [logId]);
    _signal.bump();
  }
}
