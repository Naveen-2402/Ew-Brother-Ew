import '../core/native_bridge.dart';
import '../domain/letters.dart';
import 'app_database.dart';
import 'repositories.dart';

/// Letters to oneself. The native side reads only `opens_day` and `opened_day`, to say when one
/// came back.
class LettersRepository {
  LettersRepository(this._db, this._bridge, this._signal);

  final AppDatabase _db;
  final NativeBridge _bridge;
  final DataSignal _signal;

  /// The one that comes back first is first.
  Future<List<Letter>> all() async {
    final rows = await _db.db.query('letters', orderBy: 'opens_day, id');
    return [
      for (final r in rows)
        Letter(
          id: r['id'] as int,
          text: r['text'] as String,
          written: r['written_day'] as String,
          opens: r['opens_day'] as String,
          opened: r['opened_day'] as String?,
          surprise: r['surprise'] == 1,
          guess: r['guess'] as String?,
          sure: r['sure'] as int,
          right: switch (r['was_right']) { 1 => true, 0 => false, _ => null },
        ),
    ];
  }

  /// Closes a letter until [opens]; returns its id.
  Future<int> seal({
    required String text,
    required String today,
    required String opens,
    required bool surprise,
    String? guess,
    required int sure,
  }) async {
    final id = await _db.db.insert('letters', {
      'text': text.trim(),
      'written_day': today,
      'opens_day': opens,
      'surprise': surprise ? 1 : 0,
      'guess': orNull(guess),
      'sure': sure,
    });
    await _changed();
    return id;
  }

  Future<void> open(int id, String today) => _set(id, {'opened_day': today});

  Future<void> answer(int id, {required bool right}) => _set(id, {'was_right': right ? 1 : 0});

  /// Returns how to take it back.
  Future<Future<void> Function()> remove(int id) async {
    final rows = await _db.db.query('letters', where: 'id = ?', whereArgs: [id]);
    await _db.db.delete('letters', where: 'id = ?', whereArgs: [id]);
    await _changed();
    return () async {
      for (final r in rows) {
        await _db.db.insert('letters', r);
      }
      await _changed();
    };
  }

  Future<void> _set(int id, Map<String, Object?> row) async {
    await _db.db.update('letters', row, where: 'id = ?', whereArgs: [id]);
    await _changed();
  }

  /// Native plans the notification on dataChanged.
  Future<void> _changed() async {
    _signal.bump();
    await _bridge.dataChanged();
  }
}
