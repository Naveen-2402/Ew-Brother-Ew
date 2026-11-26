import 'dart:collection';
import 'dart:math';

import 'level_rng.dart';

/// Ice Slide: you slide across ice until something stops you, and must come to rest ON the flag.
/// Sliding over the flag doesn't count, so you need something to stop against: the puzzle is
/// finding those stops. Pure logic, unit-tested in test/puzzles_test.dart.
///
/// Rules of a slide:
///  - keep moving one cell at a time in the chosen direction;
///  - stop in front of a rock or the edge of the board;
///  - stop ON snow (it's sticky);
///  - an arrow turns you to face its way and you keep sliding (level 35+);
///  - cracked ice holds once: after you leave it, it's a hole (level 50+);
///  - fall into a hole: back to the start.
enum Tile { ice, rock, snow, hole, crack, arrowUp, arrowRight, arrowDown, arrowLeft }

enum Dir {
  up(0, -1),
  right(1, 0),
  down(0, 1),
  left(-1, 0);

  const Dir(this.dx, this.dy);

  final int dx;
  final int dy;
}

/// The direction an arrow tile sends you, or null for other tiles.
Dir? arrowDir(Tile t) => switch (t) {
      Tile.arrowUp => Dir.up,
      Tile.arrowRight => Dir.right,
      Tile.arrowDown => Dir.down,
      Tile.arrowLeft => Dir.left,
      _ => null,
    };

Tile arrowTile(Dir d) => switch (d) {
      Dir.up => Tile.arrowUp,
      Dir.right => Tile.arrowRight,
      Dir.down => Tile.arrowDown,
      Dir.left => Tile.arrowLeft,
    };

/// Where a slide ends.
///  - [fell]: slid into a hole (cell is the hole).
///  - [broken]: bit i set = the i-th cracked cell ([IceBoard.cracks]) has become a hole.
///  - [via]: cells where an arrow turned you, in order (for the animation).
typedef SlideEnd = ({int cell, bool fell, int broken, List<int> via});

class IceBoard {
  IceBoard({required this.width, required this.height, required this.tiles, required this.goal})
      : cracks = [for (var i = 0; i < tiles.length; i++) if (tiles[i] == Tile.crack) i];

  final int width;
  final int height;

  /// Row-major, width * height.
  final List<Tile> tiles;
  final int goal;

  /// Cells with cracked ice, in board order; their index is their bit in a "broken" mask.
  final List<int> cracks;

  Tile at(int x, int y) => tiles[y * width + x];

  /// Slide from [from] towards [d] with the cracks in [broken] already gone.
  /// Ending on the same cell with nothing broken = blocked straight away (no move).
  SlideEnd slide(int from, Dir d, [int broken = 0]) => _walk(from, d, broken).end;

  ({SlideEnd end, bool loops}) _walk(int from, Dir d, int broken) {
    var x = from % width;
    var y = from ~/ width;
    var dir = d;
    var b = broken;
    final via = <int>[];
    var steps = 0;
    final limit = width * height * 4;
    while (true) {
      final nx = x + dir.dx;
      final ny = y + dir.dy;
      if (nx < 0 || ny < 0 || nx >= width || ny >= height) break;
      final t = at(nx, ny);
      if (t == Tile.rock) break;
      final leaving = cracks.indexOf(y * width + x);
      if (leaving >= 0) b |= 1 << leaving; // cracked ice gives way once you're off it
      x = nx;
      y = ny;
      final cell = y * width + x;
      if (t == Tile.hole) return (end: (cell: cell, fell: true, broken: b, via: via), loops: false);
      if (t == Tile.crack && (b & (1 << cracks.indexOf(cell))) != 0) {
        return (end: (cell: cell, fell: true, broken: b, via: via), loops: false);
      }
      if (t == Tile.snow) break;
      final turn = arrowDir(t);
      if (turn != null && turn != dir) {
        dir = turn;
        via.add(cell);
      }
      if (++steps > limit) return (end: (cell: cell, fell: false, broken: b, via: via), loops: true);
    }
    return (end: (cell: y * width + x, fell: false, broken: b, via: via), loops: false);
  }

  /// True if arrows can send you round in circles forever from somewhere. Such boards are
  /// never used.
  bool hasLoop() {
    for (var c = 0; c < tiles.length; c++) {
      if (tiles[c] == Tile.rock) continue;
      for (final d in Dir.values) {
        if (_walk(c, d, 0).loops) return true;
      }
    }
    return false;
  }

  /// Shortest list of moves from [from] that comes to rest on the goal; null if impossible.
  /// Breadth-first search over (position, which cracks are broken): at most
  /// width * height * 2^cracks states.
  List<Dir>? solve(int from, [int broken = 0]) {
    if (from == goal) return const [];
    final n = tiles.length;
    final startKey = broken * n + from;
    final prev = <int, (int, Dir)>{startKey: (-1, Dir.up)};
    final queue = Queue<int>()..add(startKey);
    while (queue.isNotEmpty) {
      final key = queue.removeFirst();
      final cur = key % n;
      final b = key ~/ n;
      for (final d in Dir.values) {
        final end = slide(cur, d, b);
        if (end.fell) continue;
        final next = end.broken * n + end.cell;
        if (next == key || prev.containsKey(next)) continue;
        prev[next] = (key, d);
        if (end.cell == goal) {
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

  int manhattan(int a, int b) => (a % width - b % width).abs() + (a ~/ width - b ~/ width).abs();

  /// The "just head for the flag" player: always takes the move that ends closest to the flag,
  /// never revisiting a spot. Levels it can solve are thrown away (no aha needed).
  bool greedySolves(int from, int maxMoves) {
    var cur = from;
    var broken = 0;
    final seen = <int>{from};
    for (var step = 0; step < maxMoves; step++) {
      SlideEnd? best;
      var bestDist = 1 << 30;
      for (final d in Dir.values) {
        final end = slide(cur, d, broken);
        if (end.fell || end.cell == cur || seen.contains(end.cell)) continue;
        final dist = manhattan(end.cell, goal);
        if (dist < bestDist) {
          bestDist = dist;
          best = end;
        }
      }
      if (best == null) return false;
      if (best.cell == goal) return true;
      seen.add(best.cell);
      cur = best.cell;
      broken = best.broken;
    }
    return false;
  }
}

class IceLevel {
  const IceLevel({required this.level, required this.board, required this.start, required this.solution});

  final int level;
  final IceBoard board;
  final int start;

  /// One shortest solution; its length is par.
  final List<Dir> solution;

  int get par => solution.length;

  int get width => board.width;
  int get height => board.height;
  int get goal => board.goal;
}

/// Levels where a new tile first appears (the screen shows a tip there).
abstract final class IceIntro {
  static const snow = 8;
  static const holes = 20;
  static const arrows = 35;
  static const cracks = 50;
}

/// How level [level] is shaped. Bigger boards and longer solutions as you go (par about 5 in the
/// first levels, 11-13 from level 30), then new tiles keep it fresh: snow, holes, arrows, cracks.
class IceParams {
  IceParams.forLevel(int level)
      : width = min(5 + (level - 1) ~/ 6, 9),
        height = min(7 + (level - 1) ~/ 5, 12),
        rockRate = 0.11 + min(level, 40) * 0.0015,
        snow = level < IceIntro.snow ? 0 : min(1 + (level - IceIntro.snow) ~/ 10, 4),
        holes = level < IceIntro.holes ? 0 : min(1 + (level - IceIntro.holes) ~/ 12, 5),
        arrows = level < IceIntro.arrows ? 0 : min(1 + (level - IceIntro.arrows) ~/ 12, 4),
        cracks = level < IceIntro.cracks ? 0 : min(1 + (level - IceIntro.cracks) ~/ 15, 3),
        minPar = min(2 + level ~/ 5, 12),
        aha = level >= 3;

  final int width;
  final int height;
  final double rockRate;
  final int snow;
  final int holes;
  final int arrows;
  final int cracks;

  /// Wanted solution length: minPar .. minPar + 4.
  final int minPar;

  /// Reject levels the greedy player can solve.
  final bool aha;
}

abstract final class IceGenerator {
  static const _triesPerStage = 250;

  /// Level [level] (1-based). Always returns a solvable level; the same level every time.
  /// Static so it can run in a background isolate (compute).
  static IceLevel generate(int level) {
    final lv = max(1, level);
    final p = IceParams.forLevel(lv);
    final rng = LevelRng(PuzzleGame.ice, lv);
    // If the wanted shape is hard to hit, relax it step by step instead of failing.
    for (var stage = 0; stage < 4; stage++) {
      final lo = max(1, p.minPar - stage * 2);
      final hi = p.minPar + 4 + stage;
      final aha = p.aha && stage < 3; // only the last resort allows an easy level
      for (var i = 0; i < _triesPerStage; i++) {
        final made = _candidate(lv, p, rng, lo, hi, aha);
        if (made != null) return made;
      }
    }
    return _fallback(lv);
  }

  static IceLevel? _candidate(int level, IceParams p, LevelRng rng, int lo, int hi, bool aha) {
    final n = p.width * p.height;
    final tiles = List<Tile>.filled(n, Tile.ice);
    for (var i = 0; i < n; i++) {
      if (rng.chance(p.rockRate)) tiles[i] = Tile.rock;
    }
    final free = [for (var i = 0; i < n; i++) if (tiles[i] == Tile.ice) i];
    if (free.length < 4 + p.snow + p.holes + p.arrows + p.cracks) return null;
    rng.shuffle(free);
    var k = 0;
    final start = free[k++];
    final goal = free[k++];
    for (var s = 0; s < p.snow; s++) {
      tiles[free[k++]] = Tile.snow;
    }
    for (var h = 0; h < p.holes; h++) {
      tiles[free[k++]] = Tile.hole;
    }
    for (var a = 0; a < p.arrows; a++) {
      tiles[free[k++]] = arrowTile(Dir.values[rng.nextInt(4)]);
    }
    for (var c = 0; c < p.cracks; c++) {
      tiles[free[k++]] = Tile.crack;
    }
    final board = IceBoard(width: p.width, height: p.height, tiles: List.unmodifiable(tiles), goal: goal);
    if (p.arrows > 0 && board.hasLoop()) return null;
    final sol = board.solve(start);
    if (sol == null || sol.length < lo || sol.length > hi) return null;
    if (aha && board.greedySolves(start, sol.length * 2 + 4)) return null;
    return IceLevel(level: level, board: board, start: start, solution: List.unmodifiable(sol));
  }

  /// Never reached in practice (the tests check every level up to 300); a small fixed level so
  /// the game can't get stuck.
  static IceLevel _fallback(int level) {
    const w = 5;
    const h = 5;
    final tiles = List<Tile>.filled(w * h, Tile.ice);
    tiles[2 * w + 4] = Tile.rock; // slide right along the middle row, stop in front of it
    final board = IceBoard(width: w, height: h, tiles: List.unmodifiable(tiles), goal: 2 * w + 3);
    return IceLevel(level: level, board: board, start: 2 * w, solution: const [Dir.right]);
  }
}
