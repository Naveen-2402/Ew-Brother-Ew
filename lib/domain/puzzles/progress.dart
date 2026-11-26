import 'dart:math';

/// Stars per level for one endless game, stored as a string of digits: character i holds the
/// stars for level i + 1 ('0' = not solved yet). 1000 levels take 1 KB.
class LevelProgress {
  LevelProgress.parse(String? raw)
      : _stars = [
          for (final ch in (raw ?? '').runes)
            if (ch >= 0x30 && ch <= 0x33) ch - 0x30 else 0,
        ];

  final List<int> _stars;

  int starsFor(int level) => level >= 1 && level <= _stars.length ? _stars[level - 1] : 0;

  int get solvedCount => _stars.where((s) => s > 0).length;

  int get totalStars => _stars.fold(0, (a, b) => a + b);

  /// Highest playable level: one past the highest solved level.
  int get unlocked {
    for (var i = _stars.length - 1; i >= 0; i--) {
      if (_stars[i] > 0) return i + 2;
    }
    return 1;
  }

  /// Records [stars] (1..3) for [level], keeping the better result. True if anything changed.
  bool record(int level, int stars) {
    if (level < 1) return false;
    final s = stars.clamp(1, 3);
    while (_stars.length < level) {
      _stars.add(0);
    }
    if (_stars[level - 1] >= s) return false;
    _stars[level - 1] = max(_stars[level - 1], s);
    return true;
  }

  String encode() => _stars.join();
}

/// Stars for a game with a par (fewest possible moves): 3 at par, 2 within two extra moves,
/// otherwise 1. A hint caps it at 2.
int parStars(int moves, int par, {required bool usedHint}) {
  final s = moves <= par ? 3 : (moves <= par + 2 ? 2 : 1);
  return usedHint ? min(s, 2) : s;
}

/// Stars for a game without a par: 3 without hints, 2 with one, otherwise 1.
int hintStars(int hints) => hints == 0 ? 3 : (hints == 1 ? 2 : 1);
