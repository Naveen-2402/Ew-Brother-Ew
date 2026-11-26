import 'dart:math';

import 'level_rng.dart';

/// Towers: fill an N x N grid with buildings of height 1..N. Every row and every column has each
/// height once. A number outside the grid says how many buildings you can see from there, looking
/// along that row or column: a taller building hides every shorter one behind it.
///
/// Every puzzle has exactly one answer (proven by [TowersSolver]), so it can always be solved by
/// reasoning, never by guessing. Pure logic, unit-tested in test/puzzles_test.dart.
class TowersPuzzle {
  const TowersPuzzle({
    required this.level,
    required this.n,
    required this.solution,
    required this.clues,
    required this.givens,
  });

  final int level;
  final int n;

  /// Row-major n * n heights.
  final List<int> solution;

  /// 4 * n clues, 0 = no clue: top (left to right), right (top to bottom),
  /// bottom (left to right), left (top to bottom).
  final List<int> clues;

  /// Row-major n * n, 0 = empty; non-zero cells start filled and can't be changed.
  final List<int> givens;

  int top(int c) => clues[c];
  int right(int r) => clues[n + r];
  int bottom(int c) => clues[2 * n + c];
  int left(int r) => clues[3 * n + r];
}

/// How many buildings you see looking along [line] from its first element.
int visibleCount(List<int> line) {
  var seen = 0;
  var tallest = 0;
  for (final h in line) {
    if (h > tallest) {
      tallest = h;
      seen++;
    }
  }
  return seen;
}

/// All 4n clues of a full grid, in [TowersPuzzle.clues] order.
List<int> cluesOf(int n, List<int> grid) {
  List<int> row(int r) => [for (var c = 0; c < n; c++) grid[r * n + c]];
  List<int> col(int c) => [for (var r = 0; r < n; r++) grid[r * n + c]];
  return [
    for (var c = 0; c < n; c++) visibleCount(col(c)),
    for (var r = 0; r < n; r++) visibleCount(row(r).reversed.toList()),
    for (var c = 0; c < n; c++) visibleCount(col(c).reversed.toList()),
    for (var r = 0; r < n; r++) visibleCount(row(r)),
  ];
}

/// Backtracking solver that counts solutions (up to a limit). Fills cells in reading order.
///  - Each cell starts with the heights its clues allow: a cell d steps in from a clue k can be at
///    most n - k + 1 + d tall, and a clue of n means the line climbs 1, 2, ..., n.
///  - The top and left clues are checked as lines fill up, the right and bottom ones when a line
///    is complete.
///  - [budget] caps the work: past it the count is -1 ("not proven"), which the generator treats
///    as "not unique". The cap is a step count, so the same level always comes out the same.
class TowersSolver {
  TowersSolver(this.n, this.clues, this.givens, {this.budget = 300000})
      : _grid = List<int>.filled(n * n, 0),
        _rowUsed = List<int>.filled(n, 0),
        _colUsed = List<int>.filled(n, 0),
        _allowed = List<int>.filled(n * n, 0) {
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        // (clue, steps in from that clue) for top, right, bottom, left.
        final sides = [(clues[c], r), (clues[n + r], n - 1 - c), (clues[2 * n + c], n - 1 - r), (clues[3 * n + r], c)];
        var tallest = n;
        for (final (k, d) in sides) {
          if (k != 0) tallest = min(tallest, n - k + 1 + d);
        }
        var mask = 0;
        for (var v = 1; v <= tallest; v++) {
          mask |= 1 << v;
        }
        for (final (k, d) in sides) {
          if (k == n) mask &= 1 << (d + 1);
        }
        _allowed[r * n + c] = mask;
      }
    }
  }

  final int n;
  final List<int> clues;
  final List<int> givens;
  final int budget;
  final List<int> _grid;
  final List<int> _rowUsed;
  final List<int> _colUsed;
  final List<int> _allowed;
  int _found = 0;
  int _limit = 2;
  int _steps = 0;

  /// The solutions found by the last [count], at most its limit.
  final solutions = <List<int>>[];

  /// Number of solutions, stopping once [limit] are found; -1 if [budget] ran out first.
  int count({int limit = 2}) {
    _found = 0;
    _limit = limit;
    _steps = 0;
    solutions.clear();
    _rec(0);
    return _steps > budget ? -1 : _found;
  }

  void _rec(int idx) {
    if (_found >= _limit || _steps > budget) return;
    if (idx == n * n) {
      _found++;
      solutions.add(List.of(_grid));
      return;
    }
    final r = idx ~/ n;
    final c = idx % n;
    final g = givens[idx];
    final free = _allowed[idx] & ~_rowUsed[r] & ~_colUsed[c];
    for (var v = 1; v <= n; v++) {
      final bit = 1 << v;
      if ((free & bit) == 0 || (g != 0 && v != g)) continue;
      _steps++;
      _grid[idx] = v;
      if (_fits(r, c)) {
        _rowUsed[r] |= bit;
        _colUsed[c] |= bit;
        _rec(idx + 1);
        _rowUsed[r] &= ~bit;
        _colUsed[c] &= ~bit;
      }
      _grid[idx] = 0;
      if (_found >= _limit || _steps > budget) return;
    }
  }

  /// Can [clue] still be met by a line whose first [filled] cells are set? Cells are read at
  /// [start], [start] + [step], ...
  bool _prefixOk(int clue, int start, int step, int filled) {
    if (clue == 0) return true;
    var seen = 0;
    var tallest = 0;
    for (var i = 0; i < filled; i++) {
      final h = _grid[start + i * step];
      if (h > tallest) {
        tallest = h;
        seen++;
      }
    }
    if (seen > clue) return false;
    if (tallest == n) return seen == clue; // nothing behind the tallest can be seen
    return seen + (n - filled) >= clue; // enough cells left to reach the clue
  }

  /// Buildings seen along a full line read from [start] in steps of [step].
  int _seen(int start, int step) {
    var seen = 0;
    var tallest = 0;
    for (var i = 0; i < n; i++) {
      final h = _grid[start + i * step];
      if (h > tallest) {
        tallest = h;
        seen++;
      }
    }
    return seen;
  }

  bool _fits(int r, int c) {
    if (!_prefixOk(clues[3 * n + r], r * n, 1, c + 1)) return false; // row from the left
    if (!_prefixOk(clues[c], c, n, r + 1)) return false; // column from the top
    if (c == n - 1) {
      final rc = clues[n + r];
      if (rc != 0 && _seen(r * n + n - 1, -1) != rc) return false; // row from the right
    }
    if (r == n - 1) {
      final bc = clues[2 * n + c];
      if (bc != 0 && _seen((n - 1) * n + c, -n) != bc) return false; // column from the bottom
    }
    return true;
  }
}

abstract final class TowersGenerator {
  /// Grid size by level: 4x4 to level 8, 5x5 to level 30, then 6x6.
  static int sizeFor(int level) => level <= 8 ? 4 : (level <= 30 ? 5 : 6);

  /// Level [level] (1-based); the same puzzle every time, always exactly one answer.
  /// Static so it can run in a background isolate (compute).
  static TowersPuzzle generate(int level) {
    final lv = max(1, level);
    final n = sizeFor(lv);
    final rng = LevelRng(PuzzleGame.towers, lv);
    final solution = _latinSquare(n, rng);
    final clues = cluesOf(n, solution);
    final givens = List<int>.filled(n * n, 0);

    // Progress through this size band, 0..1: later levels keep fewer clues and fewer filled cells.
    final (bandStart, bandLength) = n == 4 ? (1, 8) : (n == 5 ? (9, 22) : (31, 40));
    final p = ((lv - bandStart) / bandLength).clamp(0.0, 1.0);

    // All clues don't always pin down one answer: fill cells until they do. Each filled cell is
    // one where another answer differs, so it actually rules that answer out.
    while (true) {
      final solver = TowersSolver(n, clues, givens);
      if (solver.count() == 1) break;
      final other = solver.solutions.length == 2
          ? (_same(solver.solutions[0], solution) ? solver.solutions[1] : solver.solutions[0])
          : null;
      final pool = [
        for (var i = 0; i < n * n; i++)
          if (givens[i] == 0 && (other == null || other[i] != solution[i])) i,
      ];
      final i = pool[rng.nextInt(pool.length)];
      givens[i] = solution[i];
    }

    // Take clues away one by one while the answer is proven unique, up to a share set by level.
    final maxRemove = (4 * n * (0.25 + 0.45 * p)).round();
    final order = [for (var i = 0; i < 4 * n; i++) i];
    rng.shuffle(order);
    var removed = 0;
    for (final i in order) {
      if (removed >= maxRemove) break;
      final keep = clues[i];
      clues[i] = 0;
      if (TowersSolver(n, clues, givens).count() == 1) {
        removed++;
      } else {
        clues[i] = keep;
      }
    }

    // Easier early in each band: a few extra filled cells (more filled cells keep it unique).
    final empty = [for (var i = 0; i < n * n; i++) if (givens[i] == 0) i];
    rng.shuffle(empty);
    final extra = ((1 - p) * (n - 2)).round();
    for (final i in empty.take(extra)) {
      givens[i] = solution[i];
    }

    return TowersPuzzle(
      level: lv,
      n: n,
      solution: List.unmodifiable(solution),
      clues: List.unmodifiable(clues),
      givens: List.unmodifiable(givens),
    );
  }

  static bool _same(List<int> a, List<int> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// A random Latin square (each row and column holds 1..n once), filled cell by cell with the
  /// values in random order and backtracking.
  static List<int> _latinSquare(int n, LevelRng rng) {
    final grid = List<int>.filled(n * n, 0);
    final rowUsed = List<int>.filled(n, 0);
    final colUsed = List<int>.filled(n, 0);
    bool fill(int idx) {
      if (idx == n * n) return true;
      final r = idx ~/ n;
      final c = idx % n;
      final values = [for (var v = 1; v <= n; v++) v];
      rng.shuffle(values);
      for (final v in values) {
        final bit = 1 << v;
        if ((rowUsed[r] & bit) != 0 || (colUsed[c] & bit) != 0) continue;
        grid[idx] = v;
        rowUsed[r] |= bit;
        colUsed[c] |= bit;
        if (fill(idx + 1)) return true;
        rowUsed[r] &= ~bit;
        colUsed[c] &= ~bit;
      }
      grid[idx] = 0;
      return false;
    }

    fill(0);
    return grid;
  }
}
