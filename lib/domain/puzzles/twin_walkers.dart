import 'dart:collection';
import 'dart:math';

import 'ice_slide.dart' show Dir;
import 'level_rng.dart';

/// Twin Walkers: two boards, one orb on each. A swipe moves BOTH orbs one cell; the lower orb
/// mirrors left and right (from level 70 some lower boards are upside down: every way flips).
/// A wall or the edge holds an orb back while the other one still moves, which is the only way
/// to change how far apart they are. Win when both orbs are on their rings at the same time.
/// Pits (level 40+): if either orb would step into one, neither moves.
/// Pure logic, unit-tested in test/puzzles_test.dart.
enum TwinCell { floor, wall, pit }

/// How the lower orb follows a swipe.
enum TwinMirror {
  /// Left and right swap; up and down are the same.
  sideways,

  /// The lower board is turned round: every way flips.
  upsideDown,
}

Dir mirrored(Dir d, TwinMirror m) => switch (d) {
      Dir.left => Dir.right,
      Dir.right => Dir.left,
      Dir.up => m == TwinMirror.upsideDown ? Dir.down : Dir.up,
      Dir.down => m == TwinMirror.upsideDown ? Dir.up : Dir.down,
    };

/// Where the orbs end after a swipe. [pit]: an orb would step into a pit, so neither moved.
typedef TwinMove = ({int top, int bottom, bool pit});

class TwinBoards {
  TwinBoards({
    required this.width,
    required this.height,
    required this.top,
    required this.bottom,
    required this.topRing,
    required this.bottomRing,
    required this.mirror,
  });

  final int width;
  final int height;

  /// Row-major, width * height each.
  final List<TwinCell> top;
  final List<TwinCell> bottom;
  final int topRing;
  final int bottomRing;
  final TwinMirror mirror;

  int get cells => width * height;

  /// One cell towards [d]: the same cell if a wall or the edge is in the way, -1 for a pit.
  int _step(List<TwinCell> board, int from, Dir d) {
    final x = from % width + d.dx;
    final y = from ~/ width + d.dy;
    if (x < 0 || y < 0 || x >= width || y >= height) return from;
    final to = y * width + x;
    return switch (board[to]) {
      TwinCell.wall => from,
      TwinCell.pit => -1,
      TwinCell.floor => to,
    };
  }

  /// Swipe [d] with the upper orb on [a] and the lower one on [b].
  /// Nothing moved (both held back, or a pit) = not a move.
  TwinMove move(int a, int b, Dir d) {
    final na = _step(top, a, d);
    final nb = _step(bottom, b, mirrored(d, mirror));
    if (na < 0 || nb < 0) return (top: a, bottom: b, pit: true);
    return (top: na, bottom: nb, pit: false);
  }

  bool solved(int a, int b) => a == topRing && b == bottomRing;

  /// Shortest list of swipes from ([a], [b]) to both rings; null if there is none.
  /// Breadth-first search over (upper cell, lower cell): at most 36 * 36 states.
  List<Dir>? solve(int a, int b) {
    if (solved(a, b)) return const [];
    final n = cells;
    final startKey = a * n + b;
    final prev = <int, (int, Dir)>{startKey: (-1, Dir.up)};
    final queue = Queue<int>()..add(startKey);
    while (queue.isNotEmpty) {
      final key = queue.removeFirst();
      for (final d in Dir.values) {
        final m = move(key ~/ n, key % n, d);
        final next = m.top * n + m.bottom;
        if (m.pit || next == key || prev.containsKey(next)) continue;
        prev[next] = (key, d);
        if (solved(m.top, m.bottom)) {
          final path = <Dir>[];
          var k = next;
          while (k != startKey) {
            final (p, dir) = prev[k]!;
            path.add(dir);
            k = p;
          }
          return path.reversed.toList();
        }
        queue.add(next);
      }
    }
    return null;
  }

  /// Fewest swipes from every state (upper * cells + lower) to the rings; -1 = can't get there.
  /// Backwards from the goal, because a held-back move can't be undone by the opposite swipe.
  List<int> distancesToGoal() {
    final n = cells;
    final into = List<List<int>>.generate(n * n, (_) => <int>[]);
    for (var a = 0; a < n; a++) {
      if (top[a] != TwinCell.floor) continue;
      for (var b = 0; b < n; b++) {
        if (bottom[b] != TwinCell.floor) continue;
        final key = a * n + b;
        for (final d in Dir.values) {
          final m = move(a, b, d);
          final next = m.top * n + m.bottom;
          if (!m.pit && next != key) into[next].add(key);
        }
      }
    }
    final dist = List<int>.filled(n * n, -1);
    final goal = topRing * n + bottomRing;
    dist[goal] = 0;
    final queue = Queue<int>()..add(goal);
    while (queue.isNotEmpty) {
      final key = queue.removeFirst();
      for (final p in into[key]) {
        if (dist[p] >= 0) continue;
        dist[p] = dist[key] + 1;
        queue.add(p);
      }
    }
    return dist;
  }

  int manhattan(int a, int b) => (a % width - b % width).abs() + (a ~/ width - b ~/ width).abs();

  /// The "walk both towards their rings" player: always takes the swipe that leaves the orbs
  /// closest to their rings in total, never visiting the same pair of cells twice. Levels it can
  /// solve are thrown away (no aha needed).
  bool greedySolves(int a, int b, int maxMoves) {
    final n = cells;
    var ca = a;
    var cb = b;
    final seen = <int>{a * n + b};
    for (var step = 0; step < maxMoves; step++) {
      TwinMove? best;
      var bestDist = 1 << 30;
      for (final d in Dir.values) {
        final m = move(ca, cb, d);
        final key = m.top * n + m.bottom;
        if (m.pit || seen.contains(key)) continue;
        final dist = manhattan(m.top, topRing) + manhattan(m.bottom, bottomRing);
        if (dist < bestDist) {
          bestDist = dist;
          best = m;
        }
      }
      if (best == null) return false;
      if (solved(best.top, best.bottom)) return true;
      ca = best.top;
      cb = best.bottom;
      seen.add(ca * n + cb);
    }
    return false;
  }
}

class TwinLevel {
  const TwinLevel({required this.level, required this.boards, required this.topStart, required this.bottomStart, required this.solution});

  final int level;
  final TwinBoards boards;
  final int topStart;
  final int bottomStart;

  /// One shortest solution; its length is par.
  final List<Dir> solution;

  int get par => solution.length;
}

/// Levels where something new starts (the screen shows a tip there).
abstract final class TwinIntro {
  static const bigger = 21;
  static const pits = 40;
  static const upsideDown = 70;
}

/// How level [level] is shaped: 5x5 boards, 6x6 from level 21, a few more walls and longer
/// solutions as you go (par 4-5 at first, 14-18 from level 81), then pits and flipped boards.
class TwinParams {
  TwinParams.forLevel(int level)
      : size = level < TwinIntro.bigger ? 5 : 6,
        wallRate = 0.16 + min(level, 60) * 0.0012,
        pits = level < TwinIntro.pits ? 0 : min(1 + (level - TwinIntro.pits) ~/ 15, 3),
        minPar = min(4 + (level - 1) ~/ 8, 14),
        spread = min(4, 1 + level ~/ 10),
        aha = level >= 3;

  final int size;
  final double wallRate;
  final int pits;

  /// Wanted solution length: minPar .. minPar + spread (narrow at first, so early levels stay short).
  final int minPar;
  final int spread;

  /// Reject levels the greedy player can solve.
  final bool aha;
}

abstract final class TwinGenerator {
  static const _triesPerStage = 200;

  /// Level [level] (1-based). Always returns a solvable level; the same level every time.
  /// Static so it can run in a background isolate (compute).
  static TwinLevel generate(int level) {
    final lv = max(1, level);
    final p = TwinParams.forLevel(lv);
    final rng = LevelRng(PuzzleGame.twin, lv);
    // From level 70 about half the lower boards are upside down; always on the level that
    // introduces it, so its tip is right.
    final mirror = lv == TwinIntro.upsideDown || (lv > TwinIntro.upsideDown && rng.chance(0.5))
        ? TwinMirror.upsideDown
        : TwinMirror.sideways;
    // If the wanted shape is hard to hit, relax it step by step instead of failing.
    for (var stage = 0; stage < 4; stage++) {
      final lo = max(1, p.minPar - stage * 2);
      final hi = p.minPar + p.spread + stage;
      final aha = p.aha && stage < 3; // only the last resort allows an easy level
      for (var i = 0; i < _triesPerStage; i++) {
        final made = _candidate(lv, p, mirror, rng, lo, hi, aha);
        if (made != null) return made;
      }
    }
    return _fallback(lv);
  }

  static List<TwinCell> _board(TwinParams p, LevelRng rng) =>
      [for (var i = 0; i < p.size * p.size; i++) rng.chance(p.wallRate) ? TwinCell.wall : TwinCell.floor];

  static TwinLevel? _candidate(int level, TwinParams p, TwinMirror mirror, LevelRng rng, int lo, int hi, bool aha) {
    final n = p.size * p.size;
    final top = _board(p, rng);
    final bottom = _board(p, rng);
    for (var k = 0; k < p.pits; k++) {
      final board = rng.chance(0.5) ? top : bottom;
      final cell = rng.nextInt(n);
      if (board[cell] == TwinCell.floor) board[cell] = TwinCell.pit;
    }
    final topFree = [for (var i = 0; i < n; i++) if (top[i] == TwinCell.floor) i];
    final bottomFree = [for (var i = 0; i < n; i++) if (bottom[i] == TwinCell.floor) i];
    if (topFree.length < n ~/ 2 || bottomFree.length < n ~/ 2) return null;
    final boards = TwinBoards(
      width: p.size,
      height: p.size,
      top: List.unmodifiable(top),
      bottom: List.unmodifiable(bottom),
      topRing: topFree[rng.nextInt(topFree.length)],
      bottomRing: bottomFree[rng.nextInt(bottomFree.length)],
      mirror: mirror,
    );
    final dist = boards.distancesToGoal();
    // Starts at the wanted distance, with neither orb already on its ring.
    final starts = [
      for (final a in topFree)
        for (final b in bottomFree)
          if (a != boards.topRing && b != boards.bottomRing && dist[a * n + b] >= lo && dist[a * n + b] <= hi) a * n + b,
    ];
    if (starts.isEmpty) return null;
    final start = starts[rng.nextInt(starts.length)];
    final sol = _follow(boards, dist, start);
    if (aha && boards.greedySolves(start ~/ n, start % n, sol.length * 2 + 4)) return null;
    return TwinLevel(level: level, boards: boards, topStart: start ~/ n, bottomStart: start % n, solution: List.unmodifiable(sol));
  }

  /// A shortest route: from [start], always the first swipe that gets one step closer.
  static List<Dir> _follow(TwinBoards boards, List<int> dist, int start) {
    final n = boards.cells;
    final path = <Dir>[];
    var key = start;
    while (dist[key] > 0) {
      for (final d in Dir.values) {
        final m = boards.move(key ~/ n, key % n, d);
        final next = m.top * n + m.bottom;
        if (!m.pit && next != key && dist[next] == dist[key] - 1) {
          path.add(d);
          key = next;
          break;
        }
      }
    }
    return path;
  }

  /// Never reached in practice (the tests check every level up to 300); a small fixed level so
  /// the game can't get stuck. Swipe right: the upper orb steps right, the lower one left.
  static TwinLevel _fallback(int level) {
    const s = 5;
    final open = List<TwinCell>.unmodifiable(List.filled(s * s, TwinCell.floor));
    final boards = TwinBoards(
      width: s,
      height: s,
      top: open,
      bottom: open,
      topRing: 2 * s + 3,
      bottomRing: 2 * s + 1,
      mirror: TwinMirror.sideways,
    );
    return TwinLevel(level: level, boards: boards, topStart: 2 * s + 2, bottomStart: 2 * s + 2, solution: const [Dir.right]);
  }
}
