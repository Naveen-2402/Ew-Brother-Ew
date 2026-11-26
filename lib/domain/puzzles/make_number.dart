import 'dart:math';

import 'level_rng.dart';

/// Make the Number: combine all the numbers with + − × ÷ to reach the target. Each step takes two
/// numbers and replaces them with the result. Results must be whole and above zero (no
/// fractions, no negatives), and every number is used exactly once.
///
/// From level 5 the target can't be reached with + and − alone: you need × or ÷ somewhere.
enum Op {
  add('+'),
  sub('−'),
  mul('×'),
  div('÷');

  const Op(this.symbol);

  final String symbol;

  /// The result of a [this] b, or null if it isn't a whole number above zero.
  int? apply(int a, int b) => switch (this) {
        Op.add => a + b,
        Op.sub => a > b ? a - b : null,
        Op.mul => a * b,
        Op.div => b != 0 && a % b == 0 ? a ~/ b : null,
      };
}

/// One step: [a] [op] [b] = [result].
typedef MakeStep = ({int a, Op op, int b, int result});

class MakeNumberLevel {
  const MakeNumberLevel({required this.level, required this.numbers, required this.target, required this.solution});

  final int level;
  final List<int> numbers;
  final int target;

  /// One way to do it, step by step.
  final List<MakeStep> solution;
}

/// Every value reachable from [numbers] using all of them, with how many step orders reach it,
/// and whether any of those orders uses only + and −.
class Reach {
  final ways = <int, int>{};
  final addSubOnly = <int>{};
}

abstract final class MakeNumberSolver {
  /// Results bigger than this are never useful targets; cutting them keeps the search small.
  static const cap = 5000;

  static Reach reach(List<int> numbers) {
    final out = Reach();
    void rec(List<int> nums, bool plain) {
      if (nums.length == 1) {
        out.ways[nums[0]] = (out.ways[nums[0]] ?? 0) + 1;
        if (plain) out.addSubOnly.add(nums[0]);
        return;
      }
      for (var i = 0; i < nums.length; i++) {
        for (var j = 0; j < nums.length; j++) {
          if (i == j) continue;
          final rest = [for (var k = 0; k < nums.length; k++) if (k != i && k != j) nums[k]];
          for (final op in Op.values) {
            // + and × don't care about order: try them once per pair.
            if ((op == Op.add || op == Op.mul) && j < i) continue;
            final r = op.apply(nums[i], nums[j]);
            if (r == null || r > cap) continue;
            rec([...rest, r], plain && (op == Op.add || op == Op.sub));
          }
        }
      }
    }

    rec(numbers, true);
    return out;
  }

  /// One sequence of steps from [numbers] (all used) to [target], or null.
  static List<MakeStep>? solve(List<int> numbers, int target) {
    List<MakeStep>? rec(List<int> nums) {
      if (nums.length == 1) return nums[0] == target ? const [] : null;
      for (var i = 0; i < nums.length; i++) {
        for (var j = 0; j < nums.length; j++) {
          if (i == j) continue;
          final rest = [for (var k = 0; k < nums.length; k++) if (k != i && k != j) nums[k]];
          for (final op in Op.values) {
            if ((op == Op.add || op == Op.mul) && j < i) continue;
            final r = op.apply(nums[i], nums[j]);
            if (r == null || r > cap) continue;
            final tail = rec([...rest, r]);
            if (tail != null) return [(a: nums[i], op: op, b: nums[j], result: r), ...tail];
          }
        }
      }
      return null;
    }

    return rec(numbers);
  }
}

abstract final class MakeNumberGenerator {
  /// Levels where something new starts (the screen shows a tip there).
  static const fiveNumbers = 20;
  static const bigNumber = 35;

  /// Level [level] (1-based); the same puzzle every time, always solvable.
  /// Static so it can run in a background isolate (compute).
  static MakeNumberLevel generate(int level) {
    final lv = max(1, level);
    final rng = LevelRng(PuzzleGame.makeNumber, lv);
    final count = lv < fiveNumbers ? 4 : 5;
    final top = lv < 10 ? 9 : 12;
    final (lo, hi) = lv < 5 ? (10, 30) : (lv < 20 ? (12, 60) : (20, 120));
    // 0 = easiest (many ways) .. 1 = hardest (fewest ways) among the possible targets.
    final hardness = min(lv / 40, 1.0);
    for (var attempt = 0; attempt < 200; attempt++) {
      final numbers = [for (var i = 0; i < count; i++) rng.between(1, top)];
      if (lv >= bigNumber) numbers[0] = const [15, 20, 25, 50][rng.nextInt(4)];
      final sum = numbers.reduce((a, b) => a + b);
      final reach = MakeNumberSolver.reach(numbers);
      final candidates = [
        for (final e in reach.ways.entries)
          if (e.key >= lo &&
              e.key <= hi &&
              !numbers.contains(e.key) &&
              e.key != sum && // "add them all up" is no puzzle
              (lv < 5 || !reach.addSubOnly.contains(e.key)))
            e,
      ];
      if (candidates.isEmpty) continue;
      // Most ways first; the level picks further down the list as it gets harder.
      candidates.sort((a, b) => b.value != a.value ? b.value.compareTo(a.value) : a.key.compareTo(b.key));
      final pick = ((hardness * 0.85 + rng.nextDouble() * 0.15) * (candidates.length - 1)).round();
      final target = candidates[pick].key;
      final steps = MakeNumberSolver.solve(numbers, target)!;
      return MakeNumberLevel(level: lv, numbers: List.unmodifiable(numbers), target: target, solution: List.unmodifiable(steps));
    }
    // Never reached in practice (tests cover levels 1-300): 1 × 2 × 3 × 4 = 24.
    return MakeNumberLevel(
      level: lv,
      numbers: const [1, 2, 3, 4],
      target: 24,
      solution: List.unmodifiable(MakeNumberSolver.solve(const [1, 2, 3, 4], 24)!),
    );
  }
}
