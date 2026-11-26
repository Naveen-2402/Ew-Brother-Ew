/// Deterministic random numbers for one level of one game, so level N is always the same
/// puzzle: you can retry it, and "level 37" means the same thing tomorrow.
///
/// A small mulberry32 generator instead of dart:math's Random, whose sequence for a seed is not
/// promised to stay the same across Dart versions. Pure 32-bit integer maths.
class LevelRng {
  LevelRng(int game, int level) : _s = _mix(game * 0x9E3779B1 + level * 0x85EBCA77 + 0x27D4EB2F);

  int _s;

  static const _mask = 0xFFFFFFFF;

  static int _mix(int x) {
    var h = x & _mask;
    h = ((h ^ (h >> 16)) * 0x45D9F3B) & _mask;
    h = ((h ^ (h >> 16)) * 0x45D9F3B) & _mask;
    return (h ^ (h >> 16)) & _mask;
  }

  /// Next 32-bit value (0 .. 2^32-1).
  int next() {
    _s = (_s + 0x6D2B79F5) & _mask;
    var t = _s;
    t = ((t ^ (t >> 15)) * (t | 1)) & _mask;
    t = (t ^ (t + (((t ^ (t >> 7)) * (t | 61)) & _mask))) & _mask;
    return (t ^ (t >> 14)) & _mask;
  }

  /// 0 .. max-1.
  int nextInt(int max) {
    assert(max > 0);
    return next() % max;
  }

  /// lo .. hi, both included.
  int between(int lo, int hi) => lo + nextInt(hi - lo + 1);

  /// 0.0 (included) .. 1.0 (excluded).
  double nextDouble() => next() / 4294967296.0;

  bool chance(double p) => nextDouble() < p;

  void shuffle<T>(List<T> list) {
    for (var i = list.length - 1; i > 0; i--) {
      final j = nextInt(i + 1);
      final tmp = list[i];
      list[i] = list[j];
      list[j] = tmp;
    }
  }
}

/// Game ids for [LevelRng]. Never change a value: it would change every level of that game.
abstract final class PuzzleGame {
  static const ice = 1;
  static const jugs = 2;
  static const towers = 3;
  static const makeNumber = 4;
  static const twin = 5;
}
