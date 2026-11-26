import 'dart:collection';

import 'package:ew_brother_ew/domain/puzzles/ice_slide.dart';
import 'package:ew_brother_ew/domain/puzzles/jugs.dart';
import 'package:ew_brother_ew/domain/puzzles/level_rng.dart';
import 'package:ew_brother_ew/domain/puzzles/make_number.dart';
import 'package:ew_brother_ew/domain/puzzles/progress.dart';
import 'package:ew_brother_ew/domain/puzzles/towers.dart';
import 'package:ew_brother_ew/domain/puzzles/twin_walkers.dart';
import 'package:flutter_test/flutter_test.dart';

const levels = 300;

/// Tests that generate hundreds of levels: allow more than the default 30 s on a slow machine.
const _slow = Timeout(Duration(minutes: 5));

/// Independent shortest-path check for Ice Slide (does not reuse IceBoard.solve).
/// State = broken cracks * cells + position.
int? iceShortest(IceLevel lv) {
  final n = lv.board.tiles.length;
  final dist = <int, int>{lv.start: 0};
  final q = Queue<int>()..add(lv.start);
  while (q.isNotEmpty) {
    final cur = q.removeFirst();
    if (cur % n == lv.goal) return dist[cur];
    for (final d in Dir.values) {
      final e = lv.board.slide(cur % n, d, cur ~/ n);
      final next = e.broken * n + e.cell;
      if (e.fell || next == cur || dist.containsKey(next)) continue;
      dist[next] = dist[cur]! + 1;
      q.add(next);
    }
  }
  return null;
}

/// Independent shortest-path check for Jugs.
int? jugsShortest(JugsLevel lv) {
  String key(List<int> s) => s.join(',');
  final dist = <String, int>{key(lv.start): 0};
  final q = Queue<List<int>>()..add(lv.start);
  while (q.isNotEmpty) {
    final cur = q.removeFirst();
    if (lv.solved(cur)) return dist[key(cur)];
    for (final a in lv.actions()) {
      final n = lv.apply(cur, a);
      if (n == null || dist.containsKey(key(n))) continue;
      dist[key(n)] = dist[key(cur)]! + 1;
      q.add(n);
    }
  }
  return null;
}

/// Independent shortest-path check for Twin Walkers (forward search, does not reuse
/// TwinBoards.solve or distancesToGoal). State = upper cell * cells + lower cell.
int? twinShortest(TwinLevel lv) {
  final b = lv.boards;
  final n = b.cells;
  final start = lv.topStart * n + lv.bottomStart;
  final dist = <int, int>{start: 0};
  final q = Queue<int>()..add(start);
  while (q.isNotEmpty) {
    final cur = q.removeFirst();
    if (b.solved(cur ~/ n, cur % n)) return dist[cur];
    for (final d in Dir.values) {
      final m = b.move(cur ~/ n, cur % n, d);
      final next = m.top * n + m.bottom;
      if (m.pit || next == cur || dist.containsKey(next)) continue;
      dist[next] = dist[cur]! + 1;
      q.add(next);
    }
  }
  return null;
}

void main() {
  group('level rng', () {
    test('same game and level give the same numbers', () {
      final a = LevelRng(PuzzleGame.ice, 17);
      final b = LevelRng(PuzzleGame.ice, 17);
      for (var i = 0; i < 100; i++) {
        expect(a.next(), b.next());
      }
    });

    test('different levels differ, values stay in range', () {
      final a = LevelRng(PuzzleGame.ice, 1);
      final b = LevelRng(PuzzleGame.ice, 2);
      var same = 0;
      for (var i = 0; i < 100; i++) {
        final x = a.next();
        expect(x, inInclusiveRange(0, 0xFFFFFFFF));
        if (x == b.next()) same++;
        expect(a.between(3, 7), inInclusiveRange(3, 7));
      }
      expect(same, lessThan(3));
    });
  });

  group('ice slide', () {
    test('every level is solvable, its solution works and par is the true minimum', () {
      for (var level = 1; level <= levels; level++) {
        final lv = IceGenerator.generate(level);
        expect(lv.level, level);
        expect(lv.start, isNot(lv.goal), reason: 'level $level');
        expect(lv.board.tiles[lv.start], Tile.ice, reason: 'level $level start');
        expect(lv.board.tiles[lv.goal], Tile.ice, reason: 'level $level goal');
        expect(lv.par, greaterThan(0), reason: 'level $level');

        var pos = lv.start;
        var broken = 0;
        for (final d in lv.solution) {
          final e = lv.board.slide(pos, d, broken);
          expect(e.fell, isFalse, reason: 'level $level falls');
          expect(e.cell != pos || e.broken != broken, isTrue, reason: 'level $level no-op move');
          pos = e.cell;
          broken = e.broken;
        }
        expect(pos, lv.goal, reason: 'level $level solution ends on the flag');
        expect(iceShortest(lv), lv.par, reason: 'level $level par');
      }
    }, timeout: _slow);

    test('levels are the same every time', () {
      for (final level in [1, 9, 33, 120]) {
        final a = IceGenerator.generate(level);
        final b = IceGenerator.generate(level);
        expect(a.board.tiles, b.board.tiles);
        expect(a.start, b.start);
        expect(a.goal, b.goal);
        expect(a.solution, b.solution);
      }
    });

    test('from level 3 most levels beat the "head for the flag" player', () {
      var beaten = 0;
      for (var level = 3; level <= 102; level++) {
        final lv = IceGenerator.generate(level);
        if (!lv.board.greedySolves(lv.start, lv.par * 2 + 4)) beaten++;
      }
      expect(beaten, greaterThanOrEqualTo(90));
    }, timeout: _slow);

    test('gets harder: longer solutions later on', () {
      double avg(int from, int to) {
        var sum = 0;
        for (var l = from; l <= to; l++) {
          sum += IceGenerator.generate(l).par;
        }
        return sum / (to - from + 1);
      }

      expect(avg(41, 60), greaterThan(avg(1, 20) + 3));
    }, timeout: _slow);

    test('slide rules: rocks, snow and holes', () {
      // Row of 5: start at 0, rock at 4 -> stops at 3. Snow at 2 -> stops on 2. Hole at 2 -> falls.
      IceBoard row(List<Tile> t) => IceBoard(width: 5, height: 1, tiles: t, goal: 3);
      (int, bool) end(SlideEnd e) => (e.cell, e.fell);
      const i = Tile.ice;
      expect(end(row([i, i, i, i, Tile.rock]).slide(0, Dir.right)), (3, false));
      expect(end(row([i, i, Tile.snow, i, i]).slide(0, Dir.right)), (2, false));
      expect(end(row([i, i, Tile.hole, i, i]).slide(0, Dir.right)), (2, true));
      expect(end(row([i, i, i, i, i]).slide(0, Dir.left)), (0, false)); // edge: no move
    });

    test('arrows turn you and keep you sliding', () {
      // 3x3, arrow pointing down in the top-right corner: slide right from 0 -> turns at 2 -> ends at 8.
      const i = Tile.ice;
      final b = IceBoard(width: 3, height: 3, tiles: [i, i, Tile.arrowDown, i, i, i, i, i, i], goal: 8);
      final e = b.slide(0, Dir.right);
      expect(e.cell, 8);
      expect(e.fell, isFalse);
      expect(e.via, [2]);
      expect(b.solve(0), [Dir.right]);
    });

    test('two arrows facing each other are a loop and such boards are rejected', () {
      const i = Tile.ice;
      final b = IceBoard(width: 4, height: 1, tiles: [i, Tile.arrowRight, Tile.arrowLeft, i], goal: 3);
      expect(b.hasLoop(), isTrue);
    });

    test('cracked ice holds once, then it is a hole', () {
      // Column of 4: 0 ice, 1 crack, 2 ice, 3 rock... laid out as a row: [ice, crack, ice, rock].
      const i = Tile.ice;
      final b = IceBoard(width: 4, height: 1, tiles: [i, Tile.crack, i, Tile.rock], goal: 2);
      final first = b.slide(0, Dir.right); // over the crack, stop at 2 in front of the rock
      expect((first.cell, first.fell), (2, false));
      expect(first.broken, 1, reason: 'left the crack behind: it gave way');
      final back = b.slide(2, Dir.left, first.broken); // back over it: it's a hole now
      expect((back.cell, back.fell), (1, true));
      expect(b.slide(2, Dir.left).fell, isFalse, reason: 'whole crack still holds');
    });

    test('levels with arrows never loop, and arrows and cracks appear on time', () {
      for (var level = IceIntro.arrows; level <= IceIntro.arrows + 40; level++) {
        final lv = IceGenerator.generate(level);
        expect(lv.board.hasLoop(), isFalse, reason: 'level $level');
      }
      bool has(int level, bool Function(Tile) test) => IceGenerator.generate(level).board.tiles.any(test);
      expect(has(IceIntro.arrows - 1, (t) => arrowDir(t) != null), isFalse);
      expect(has(IceIntro.arrows, (t) => arrowDir(t) != null), isTrue);
      expect(has(IceIntro.cracks - 1, (t) => t == Tile.crack), isFalse);
      expect(has(IceIntro.cracks, (t) => t == Tile.crack), isTrue);
    }, timeout: _slow);

    test('stars', () {
      expect(parStars(5, 5, usedHint: false), 3);
      expect(parStars(4, 5, usedHint: false), 3);
      expect(parStars(7, 5, usedHint: false), 2);
      expect(parStars(8, 5, usedHint: false), 1);
      expect(parStars(5, 5, usedHint: true), 2);
      expect(parStars(8, 5, usedHint: true), 1);
      expect(hintStars(0), 3);
      expect(hintStars(1), 2);
      expect(hintStars(4), 1);
    });
  });

  group('jugs', () {
    test('every level is solvable, its solution works and par is the true minimum', () {
      for (var level = 1; level <= levels; level++) {
        final lv = JugsGenerator.generate(level);
        expect(lv.level, level);
        expect(lv.caps.toSet().length, lv.caps.length, reason: 'level $level: different sizes');
        expect(lv.caps.every((cap) => cap >= 2 && cap <= 31), isTrue, reason: 'level $level caps');
        expect(lv.solved(lv.start), isFalse, reason: 'level $level already solved');
        expect(lv.shareMode, JugsGenerator.isShareLevel(level));
        if (!lv.shareMode) expect(lv.caps.contains(lv.target), isFalse, reason: 'level $level trivial fill');

        var s = lv.start;
        for (final a in lv.solution) {
          final n = lv.apply(s, a);
          expect(n, isNotNull, reason: 'level $level: $a does nothing');
          s = n!;
        }
        expect(lv.solved(s), isTrue, reason: 'level $level solution reaches the target');
        expect(jugsShortest(lv), lv.par, reason: 'level $level par');
      }
    }, timeout: _slow);

    test('share levels never fill or empty, and keep the total', () {
      for (var level = 20; level <= 80; level++) {
        final lv = JugsGenerator.generate(level);
        if (!lv.shareMode) continue;
        final total = lv.start.reduce((a, b) => a + b);
        expect(lv.solution.every((a) => a.kind == JugKind.pour), isTrue, reason: 'level $level');
        expect(lv.apply(lv.start, const JugAction.fill(1)), isNull);
        var s = lv.start;
        for (final a in lv.solution) {
          s = lv.apply(s, a)!;
          expect(s.reduce((a, b) => a + b), total, reason: 'level $level water is kept');
        }
      }
    });

    test('pouring stops when the source is empty or the target is full', () {
      const lv = JugsLevel(level: 0, caps: [5, 3], start: [5, 1], target: 4, shareMode: false, solution: []);
      expect(lv.apply(const [5, 1], const JugAction.pour(0, 1)), [3, 3]);
      expect(lv.apply(const [1, 0], const JugAction.pour(0, 1)), [0, 1]);
      expect(lv.apply(const [5, 3], const JugAction.pour(0, 1)), isNull); // nowhere to pour
      expect(lv.apply(const [5, 0], const JugAction.fill(0)), isNull); // already full
      expect(lv.apply(const [0, 2], const JugAction.empty(0)), isNull); // already empty
    });

    test('classic 5 and 3 to get 4 takes 6 moves', () {
      expect(JugsLevel.solveFrom(const [5, 3], const [0, 0], 4, shareMode: false)!.length, 6);
    });

    test('levels are the same every time, and get harder', () {
      for (final level in [1, 14, 23, 200]) {
        final a = JugsGenerator.generate(level);
        final b = JugsGenerator.generate(level);
        expect(a.caps, b.caps);
        expect(a.target, b.target);
        expect(a.solution, b.solution);
      }
      double avg(int from, int to) {
        var sum = 0;
        for (var l = from; l <= to; l++) {
          sum += JugsGenerator.generate(l).par;
        }
        return sum / (to - from + 1);
      }

      expect(avg(31, 50), greaterThan(avg(1, 10) + 2));
    }, timeout: _slow);
  });

  group('level progress', () {
    test('records the best stars and unlocks the next level', () {
      final p = LevelProgress.parse('');
      expect(p.unlocked, 1);
      expect(p.record(1, 2), isTrue);
      expect(p.record(1, 1), isFalse); // worse result is not kept
      expect(p.record(1, 3), isTrue);
      expect(p.record(3, 1), isTrue); // replaying ahead is fine
      expect(p.unlocked, 4);
      expect(p.solvedCount, 2);
      expect(p.totalStars, 4);
      expect(p.encode(), '301');
      final again = LevelProgress.parse(p.encode());
      expect(again.starsFor(1), 3);
      expect(again.starsFor(2), 0);
      expect(again.starsFor(3), 1);
    });

    test('ignores junk in the stored text', () {
      final p = LevelProgress.parse('3x9');
      expect(p.starsFor(1), 3);
      expect(p.starsFor(2), 0);
      expect(p.starsFor(3), 0);
      expect(p.unlocked, 2);
    });
  });

  group('towers', () {
    // 6x6 uniqueness proofs are the slow part: every level up to 45, then samples.
    final sample = [for (var l = 1; l <= 45; l++) l, 60, 90, 140, 200, 300];

    test('every sampled level has exactly one answer and fits its own rules', () {
      for (final level in sample) {
        final p = TowersGenerator.generate(level);
        final n = p.n;
        expect(n, TowersGenerator.sizeFor(level));
        // A Latin square: each row and column holds 1..n once.
        for (var k = 0; k < n; k++) {
          expect({for (var c = 0; c < n; c++) p.solution[k * n + c]}, {for (var v = 1; v <= n; v++) v}, reason: 'level $level row $k');
          expect({for (var r = 0; r < n; r++) p.solution[r * n + k]}, {for (var v = 1; v <= n; v++) v}, reason: 'level $level col $k');
        }
        // Clues shown match the answer; filled cells are part of the answer.
        final full = cluesOf(n, p.solution);
        for (var i = 0; i < 4 * n; i++) {
          if (p.clues[i] != 0) expect(p.clues[i], full[i], reason: 'level $level clue $i');
        }
        for (var i = 0; i < n * n; i++) {
          if (p.givens[i] != 0) expect(p.givens[i], p.solution[i], reason: 'level $level given $i');
        }
        expect(p.givens.where((g) => g == 0).length, greaterThan(n), reason: 'level $level leaves cells to fill');
        final solver = TowersSolver(n, p.clues, p.givens, budget: 50000000);
        expect(solver.count(), 1, reason: 'level $level unique');
        expect(solver.solutions.single, p.solution, reason: 'level $level the one answer');
      }
    }, timeout: _slow);

    test('levels are the same every time', () {
      for (final level in [3, 12, 33]) {
        final a = TowersGenerator.generate(level);
        final b = TowersGenerator.generate(level);
        expect(a.solution, b.solution);
        expect(a.clues, b.clues);
        expect(a.givens, b.givens);
      }
    });

    test('visible count', () {
      expect(visibleCount([1, 2, 3, 4]), 4);
      expect(visibleCount([4, 3, 2, 1]), 1);
      expect(visibleCount([2, 1, 4, 3]), 2);
      expect(visibleCount([3, 1, 2, 5, 4]), 2);
    });

    test('solver finds both answers of an ambiguous grid', () {
      // 2x2 with no clues and nothing filled: [1,2,2,1] and [2,1,1,2].
      final s = TowersSolver(2, List.filled(8, 0), List.filled(4, 0));
      expect(s.count(), 2);
    });
  });

  group('make the number', () {
    test('operations only give whole numbers above zero', () {
      expect(Op.add.apply(3, 4), 7);
      expect(Op.sub.apply(9, 4), 5);
      expect(Op.sub.apply(4, 9), isNull);
      expect(Op.sub.apply(4, 4), isNull);
      expect(Op.mul.apply(6, 7), 42);
      expect(Op.div.apply(12, 4), 3);
      expect(Op.div.apply(12, 5), isNull);
    });

    test('every level up to 300 is solvable with every number used once', () {
      for (var level = 1; level <= levels; level++) {
        final lv = MakeNumberGenerator.generate(level);
        expect(lv.numbers.length, level < MakeNumberGenerator.fiveNumbers ? 4 : 5, reason: 'level $level');
        expect(lv.numbers.contains(lv.target), isFalse, reason: 'level $level target is one of the numbers');
        expect(lv.target, isNot(lv.numbers.reduce((a, b) => a + b)), reason: 'level $level just the sum');

        // Replay the stored solution on the real numbers.
        final pool = List.of(lv.numbers);
        for (final step in lv.solution) {
          expect(pool.remove(step.a), isTrue, reason: 'level $level uses ${step.a}');
          expect(pool.remove(step.b), isTrue, reason: 'level $level uses ${step.b}');
          expect(step.op.apply(step.a, step.b), step.result, reason: 'level $level step');
          pool.add(step.result);
        }
        expect(pool, [lv.target], reason: 'level $level ends on the target');

        if (level >= 5) {
          final reach = MakeNumberSolver.reach(lv.numbers);
          expect(reach.addSubOnly.contains(lv.target), isFalse, reason: 'level $level needs × or ÷');
        }
      }
    }, timeout: _slow);

    test('levels are the same every time', () {
      for (final level in [1, 19, 36, 250]) {
        final a = MakeNumberGenerator.generate(level);
        final b = MakeNumberGenerator.generate(level);
        expect(a.numbers, b.numbers);
        expect(a.target, b.target);
      }
    });
  });

  group('twin walkers', () {
    test('every level is solvable, its solution works and par is the true minimum', () {
      for (var level = 1; level <= levels; level++) {
        final lv = TwinGenerator.generate(level);
        final b = lv.boards;
        expect(lv.level, level);
        expect(b.top[lv.topStart], TwinCell.floor, reason: 'level $level');
        expect(b.bottom[lv.bottomStart], TwinCell.floor, reason: 'level $level');
        expect(b.top[b.topRing], TwinCell.floor, reason: 'level $level');
        expect(b.bottom[b.bottomRing], TwinCell.floor, reason: 'level $level');
        expect(lv.topStart != b.topRing && lv.bottomStart != b.bottomRing, isTrue, reason: 'level $level starts on a ring');
        expect(lv.par, greaterThan(0), reason: 'level $level');

        var top = lv.topStart;
        var bottom = lv.bottomStart;
        for (final d in lv.solution) {
          final m = b.move(top, bottom, d);
          expect(m.pit, isFalse, reason: 'level $level pit');
          expect(m.top != top || m.bottom != bottom, isTrue, reason: 'level $level no-op move');
          top = m.top;
          bottom = m.bottom;
        }
        expect(b.solved(top, bottom), isTrue, reason: 'level $level solution ends on both rings');
        expect(twinShortest(lv), lv.par, reason: 'level $level par');
      }
    }, timeout: _slow);

    test('levels are the same every time', () {
      for (final level in [1, 22, 45, 180]) {
        final a = TwinGenerator.generate(level);
        final b = TwinGenerator.generate(level);
        expect(a.boards.top, b.boards.top);
        expect(a.boards.bottom, b.boards.bottom);
        expect(a.boards.mirror, b.boards.mirror);
        expect((a.topStart, a.bottomStart), (b.topStart, b.bottomStart));
        expect(a.solution, b.solution);
      }
    });

    test('from level 3 most levels beat the "walk both to the rings" player', () {
      var beaten = 0;
      for (var level = 3; level <= 102; level++) {
        final lv = TwinGenerator.generate(level);
        if (!lv.boards.greedySolves(lv.topStart, lv.bottomStart, lv.par * 2 + 4)) beaten++;
      }
      expect(beaten, greaterThanOrEqualTo(90));
    }, timeout: _slow);

    test('gets harder: short first levels, longer solutions later', () {
      double avg(int from, int to) {
        var sum = 0;
        for (var l = from; l <= to; l++) {
          sum += TwinGenerator.generate(l).par;
        }
        return sum / (to - from + 1);
      }

      expect(TwinGenerator.generate(1).par, lessThanOrEqualTo(6));
      expect(avg(41, 60), greaterThan(avg(1, 20) + 3));
    }, timeout: _slow);

    test('pits and upside-down boards appear on time', () {
      bool hasPit(TwinLevel lv) => lv.boards.top.contains(TwinCell.pit) || lv.boards.bottom.contains(TwinCell.pit);
      for (var level = 1; level < TwinIntro.pits; level++) {
        expect(hasPit(TwinGenerator.generate(level)), isFalse, reason: 'level $level');
      }
      var pits = 0;
      for (var level = TwinIntro.pits; level < TwinIntro.pits + 20; level++) {
        if (hasPit(TwinGenerator.generate(level))) pits++;
      }
      expect(pits, greaterThanOrEqualTo(10));
      for (var level = 1; level < TwinIntro.upsideDown; level++) {
        expect(TwinGenerator.generate(level).boards.mirror, TwinMirror.sideways, reason: 'level $level');
      }
      expect(TwinGenerator.generate(TwinIntro.upsideDown).boards.mirror, TwinMirror.upsideDown);
    }, timeout: _slow);

    test('move rules: mirror, walls hold one orb back, pits stop both', () {
      // 3x3 boards. Upper orb in the middle (4), lower orb in the middle (4).
      TwinBoards boards(List<TwinCell> top, List<TwinCell> bottom, TwinMirror m) => TwinBoards(
            width: 3,
            height: 3,
            top: top,
            bottom: bottom,
            topRing: 0,
            bottomRing: 0,
            mirror: m,
          );
      final open = List.filled(9, TwinCell.floor);
      final s = boards(open, open, TwinMirror.sideways);
      expect(s.move(4, 4, Dir.right), (top: 5, bottom: 3, pit: false)); // mirrored sideways
      expect(s.move(4, 4, Dir.up), (top: 1, bottom: 1, pit: false)); // up stays up
      final u = boards(open, open, TwinMirror.upsideDown);
      expect(u.move(4, 4, Dir.up), (top: 1, bottom: 7, pit: false)); // every way flips
      final wall = [...open]..[5] = TwinCell.wall;
      expect(boards(wall, open, TwinMirror.sideways).move(4, 4, Dir.right), (top: 4, bottom: 3, pit: false));
      expect(s.move(2, 4, Dir.right), (top: 2, bottom: 3, pit: false)); // the edge holds it too
      final pit = [...open]..[3] = TwinCell.pit;
      expect(boards(open, pit, TwinMirror.sideways).move(4, 4, Dir.right), (top: 4, bottom: 4, pit: true));
    });
  });
}
