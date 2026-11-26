import 'dart:collection';
import 'dart:math';

import 'level_rng.dart';

/// Jugs: get exactly [JugsLevel.target] litres in any jug. You can fill a jug from the tap, empty
/// it, or pour one jug into another until the first is empty or the second is full. There are no
/// markings, so the only amounts you can be sure of come from those moves.
///
/// From level 20, every third level is "share" mode: no tap and no sink. The biggest jug starts
/// full and you can only pour between jugs.
enum JugKind { fill, empty, pour }

class JugAction {
  const JugAction.fill(this.from)
      : kind = JugKind.fill,
        to = -1;
  const JugAction.empty(this.from)
      : kind = JugKind.empty,
        to = -1;
  const JugAction.pour(this.from, this.to) : kind = JugKind.pour;

  final JugKind kind;
  final int from;
  final int to;

  @override
  bool operator ==(Object other) => other is JugAction && other.kind == kind && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(kind, from, to);

  @override
  String toString() => switch (kind) {
        JugKind.fill => 'fill $from',
        JugKind.empty => 'empty $from',
        JugKind.pour => 'pour $from>$to',
      };
}

class JugsLevel {
  const JugsLevel({
    required this.level,
    required this.caps,
    required this.start,
    required this.target,
    required this.shareMode,
    required this.solution,
  });

  final int level;

  /// Capacity of each jug in litres.
  final List<int> caps;

  /// Litres in each jug at the start.
  final List<int> start;
  final int target;

  /// No tap and no sink: only pouring.
  final bool shareMode;

  /// One shortest solution; its length is par.
  final List<JugAction> solution;

  int get par => solution.length;

  bool solved(List<int> state) => state.contains(target);

  /// Every action allowed in this mode, in a fixed order.
  List<JugAction> actions() => [
        if (!shareMode) for (var i = 0; i < caps.length; i++) JugAction.fill(i),
        if (!shareMode) for (var i = 0; i < caps.length; i++) JugAction.empty(i),
        for (var i = 0; i < caps.length; i++)
          for (var j = 0; j < caps.length; j++)
            if (i != j) JugAction.pour(i, j),
      ];

  /// The state after [a], or null if [a] changes nothing (or isn't allowed in this mode).
  List<int>? apply(List<int> state, JugAction a) => applyTo(caps, state, a, shareMode: shareMode);

  static List<int>? applyTo(List<int> caps, List<int> state, JugAction a, {required bool shareMode}) {
    final s = List<int>.of(state);
    switch (a.kind) {
      case JugKind.fill:
        if (shareMode || s[a.from] == caps[a.from]) return null;
        s[a.from] = caps[a.from];
      case JugKind.empty:
        if (shareMode || s[a.from] == 0) return null;
        s[a.from] = 0;
      case JugKind.pour:
        final amount = min(s[a.from], caps[a.to] - s[a.to]);
        if (amount <= 0) return null;
        s[a.from] -= amount;
        s[a.to] += amount;
    }
    return s;
  }

  /// Shortest list of actions from [from] to any jug holding the target; null if impossible.
  List<JugAction>? solve(List<int> from) => solveFrom(caps, from, target, shareMode: shareMode);

  static List<JugAction>? solveFrom(List<int> caps, List<int> from, int target, {required bool shareMode}) {
    if (from.contains(target)) return const [];
    final probe = JugsLevel(level: 0, caps: caps, start: from, target: target, shareMode: shareMode, solution: const []);
    final actions = probe.actions();
    final prev = <int, (int, JugAction)>{_key(from): (-1, const JugAction.fill(0))};
    final queue = Queue<List<int>>()..add(from);
    while (queue.isNotEmpty) {
      final cur = queue.removeFirst();
      final ck = _key(cur);
      for (final a in actions) {
        final next = applyTo(caps, cur, a, shareMode: shareMode);
        if (next == null) continue;
        final nk = _key(next);
        if (prev.containsKey(nk)) continue;
        prev[nk] = (ck, a);
        if (next.contains(target)) {
          final path = <JugAction>[];
          var k = nk;
          final startKey = _key(from);
          while (k != startKey) {
            final (p, act) = prev[k]!;
            path.add(act);
            k = p;
          }
          return path.reversed.toList();
        }
        queue.add(next);
      }
    }
    return null;
  }

  /// Litres are at most 31 per jug, so 5 bits each.
  static int _key(List<int> s) {
    var k = 0;
    for (final v in s) {
      k = (k << 5) | v;
    }
    return k;
  }

  /// The "get as close to the target as you can" player: takes the action that brings some jug
  /// nearest to the target, never repeating a state. Levels it solves are thrown away.
  bool greedySolves(int maxMoves) {
    var cur = start;
    final seen = <int>{_key(cur)};
    final acts = actions();
    for (var step = 0; step < maxMoves; step++) {
      List<int>? best;
      var bestGap = 1 << 30;
      for (final a in acts) {
        final next = apply(cur, a);
        if (next == null || seen.contains(_key(next))) continue;
        final gap = next.map((v) => (v - target).abs()).reduce(min);
        if (gap < bestGap) {
          bestGap = gap;
          best = next;
        }
      }
      if (best == null) return false;
      if (solved(best)) return true;
      seen.add(_key(best));
      cur = best;
    }
    return false;
  }
}

abstract final class JugsGenerator {
  static const _triesPerStage = 200;

  /// Share mode on every third level from 20.
  static bool isShareLevel(int level) => level >= 20 && level % 3 == 2;

  /// Level [level] (1-based). Always solvable; the same level every time. Static so it can run
  /// in a background isolate (compute).
  static JugsLevel generate(int level) {
    final lv = max(1, level);
    final share = isShareLevel(lv);
    final rng = LevelRng(PuzzleGame.jugs, lv);
    final jugs = share || lv >= 15 ? 3 : 2;
    final maxCap = jugs == 2 ? min(5 + lv ~/ 2, 15) : min(8 + (lv - 10) ~/ 3, 17);
    final minPar = min(2 + lv ~/ 5, 12);
    final aha = lv >= 4;
    for (var stage = 0; stage < 4; stage++) {
      final lo = max(1, minPar - stage * 2);
      final hi = minPar + 5 + stage;
      final useAha = aha && stage < 3; // only the last resort allows an easy level
      for (var i = 0; i < _triesPerStage; i++) {
        final made = _candidate(lv, rng, jugs, maxCap, share, lo, hi, useAha);
        if (made != null) return made;
      }
    }
    return _fallback(lv);
  }

  static JugsLevel? _candidate(int level, LevelRng rng, int jugs, int maxCap, bool share, int lo, int hi, bool aha) {
    // Different sizes, biggest first.
    final caps = <int>{};
    var guard = 0;
    while (caps.length < jugs && guard++ < 50) {
      caps.add(rng.between(2, maxCap));
    }
    if (caps.length < jugs) return null;
    final sorted = caps.toList()..sort((a, b) => b.compareTo(a));
    final start = share ? [sorted[0], for (var i = 1; i < jugs; i++) 0] : List<int>.filled(jugs, 0);
    final target = rng.between(1, sorted[0] - 1);
    // Filling a jug of exactly the target size, or starting with it, is no puzzle.
    if (!share && sorted.contains(target)) return null;
    if (start.contains(target)) return null;
    final sol = JugsLevel.solveFrom(sorted, start, target, shareMode: share);
    if (sol == null || sol.length < lo || sol.length > hi) return null;
    final made = JugsLevel(
      level: level,
      caps: List.unmodifiable(sorted),
      start: List.unmodifiable(start),
      target: target,
      shareMode: share,
      solution: List.unmodifiable(sol),
    );
    if (aha && made.greedySolves(sol.length * 2 + 2)) return null;
    return made;
  }

  /// The classic 5 L and 3 L jugs, get 4 L (6 moves). Only if generation ever came up empty.
  static JugsLevel _fallback(int level) => JugsLevel(
        level: level,
        caps: const [5, 3],
        start: const [0, 0],
        target: 4,
        shareMode: false,
        solution: List.unmodifiable(JugsLevel.solveFrom(const [5, 3], const [0, 0], 4, shareMode: false)!),
      );
}
