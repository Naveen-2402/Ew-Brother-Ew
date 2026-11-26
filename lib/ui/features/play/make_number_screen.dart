import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/games_repository.dart';
import '../../../domain/puzzles/make_number.dart';
import '../../../domain/puzzles/progress.dart';
import '../../core/theme.dart';
import 'puzzle_common.dart';

/// Make the Number: tap a number, an operation, then another number; the two merge into the
/// result. Use every number to land exactly on the target. Endless levels from
/// domain/puzzles/make_number.dart.
class MakeNumberScreen extends StatefulWidget {
  const MakeNumberScreen({super.key});

  @override
  State<MakeNumberScreen> createState() => _MakeNumberScreenState();
}

/// A number on the table. [id] keeps a tile's identity while others merge away.
typedef _Tile = ({int id, int value});

class _MakeNumberScreenState extends State<MakeNumberScreen> with EndlessPuzzle<MakeNumberScreen> {
  MakeNumberLevel? _lv;
  List<_Tile> _tiles = const [];
  final _history = <(List<_Tile>, List<MakeStep>)>[];
  List<MakeStep> _steps = const [];
  int? _first; // selected tile id
  Op? _op;
  int _nextId = 0;
  int _hints = 0;
  MakeStep? _hint;
  String? _error;
  bool _won = false;
  int _wonStars = 0;

  @override
  String get starsKey => GamesRepository.makeStars;

  @override
  String get gameTitle => 'Make the Number';

  @override
  List<(IconData, String)> get howTo => const [
        (Icons.flag_rounded, 'Use every number exactly once to make the target.'),
        (Icons.touch_app_rounded, 'Tap a number, then + − × or ÷, then another number. The two become the result.'),
        (Icons.block_rounded, 'Results must be whole numbers above zero: no fractions, no negatives.'),
        (Icons.psychology_alt_rounded, 'From level 5, + and − alone never get there.'),
        (Icons.star_rounded, '3 stars without hints.'),
      ];

  @override
  Future<void> loadLevel(int next) async {
    setState(() {
      _lv = null;
      level = next;
    });
    final lv = await compute(MakeNumberGenerator.generate, next);
    if (!mounted || next != level) return;
    _nextId = 0;
    setState(() {
      _lv = lv;
      _tiles = [for (final v in lv.numbers) (id: _nextId++, value: v)];
      _steps = const [];
      _history.clear();
      _first = null;
      _op = null;
      _hints = 0;
      _hint = null;
      _error = null;
      _won = false;
    });
  }

  void _tapTile(_Tile t) {
    if (_won) return;
    HapticFeedback.selectionClick();
    final first = _first;
    final op = _op;
    setState(() => _error = null);
    if (first == null || first == t.id) {
      setState(() {
        _first = first == t.id ? null : t.id;
        _op = null;
      });
      return;
    }
    if (op == null) {
      setState(() => _first = t.id); // switch to this number
      return;
    }
    final a = _tiles.firstWhere((x) => x.id == first);
    final r = op.apply(a.value, t.value);
    if (r == null) {
      HapticFeedback.heavyImpact();
      setState(() {
        _error = '${a.value} ${op.symbol} ${t.value} isn\'t allowed: results must be whole numbers above 0.';
        _op = null;
      });
      return;
    }
    _combine(a, op, t, r);
  }

  void _combine(_Tile a, Op op, _Tile b, int r) {
    HapticFeedback.lightImpact();
    _history.add((_tiles, _steps));
    setState(() {
      // The result takes the second number's place.
      _tiles = [
        for (final x in _tiles)
          if (x.id == b.id) (id: _nextId++, value: r) else if (x.id != a.id) x,
      ];
      _steps = [..._steps, (a: a.value, op: op, b: b.value, result: r)];
      _first = null;
      _op = null;
      _hint = null;
    });
    final lv = _lv!;
    if (_tiles.length == 1 && _tiles.first.value == lv.target) {
      HapticFeedback.mediumImpact();
      final stars = hintStars(_hints);
      setState(() {
        _won = true;
        _wonStars = stars;
      });
      saveStars(lv.level, stars);
    }
  }

  void _undo() {
    if (_history.isEmpty || _won) return;
    final (tiles, steps) = _history.removeLast();
    setState(() {
      _tiles = tiles;
      _steps = steps;
      _first = null;
      _op = null;
      _hint = null;
      _error = null;
    });
  }

  void _restart() {
    final lv = _lv;
    if (lv == null) return;
    setState(() {
      _tiles = [for (final v in lv.numbers) (id: _nextId++, value: v)];
      _steps = const [];
      _history.clear();
      _first = null;
      _op = null;
      _hint = null;
      _error = null;
      _won = false;
    });
  }

  void _showHint() {
    final lv = _lv;
    if (lv == null || _won) return;
    final path = MakeNumberSolver.solve([for (final t in _tiles) t.value], lv.target);
    setState(() {
      _first = null;
      _op = null;
      if (path == null || path.isEmpty) {
        _error = 'No way to the target from here. Undo a step or restart.';
        _hint = null;
      } else {
        _hints++;
        _hint = path.first;
        _error = null;
      }
    });
  }

  Widget? _tip(EwColors c) {
    final lv = _lv!;
    if (_error != null) return PuzzleTip(text: _error!, icon: Icons.block_rounded, color: c.bad);
    final h = _hint;
    if (h != null) {
      return PuzzleTip(text: 'Try ${h.a} ${h.op.symbol} ${h.b} = ${h.result}.', icon: Icons.lightbulb_rounded, color: c.warn);
    }
    if (!_won && _tiles.length == 1) {
      return PuzzleTip(text: 'That makes ${_tiles.first.value}, not ${lv.target}. Undo or restart.', icon: Icons.undo_rounded, color: c.bad);
    }
    if (_first != null && _op == null) return const PuzzleTip(text: 'Now pick + − × or ÷.', icon: Icons.touch_app_rounded);
    if (_op != null) return const PuzzleTip(text: 'Now tap the second number.', icon: Icons.touch_app_rounded);
    if (_steps.isNotEmpty) return null;
    if (level <= 2) {
      return const PuzzleTip(text: 'Tap a number, an operation, then another number. Use them all.', icon: Icons.info_outline_rounded);
    }
    return switch (level) {
      5 => const PuzzleTip(text: 'From now on + and − alone won\'t do it.', icon: Icons.psychology_alt_rounded),
      MakeNumberGenerator.fiveNumbers => const PuzzleTip(text: 'New: five numbers.', icon: Icons.add_circle_outline_rounded),
      MakeNumberGenerator.bigNumber => const PuzzleTip(text: 'New: one big number in the mix.', icon: Icons.add_circle_outline_rounded),
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final lv = _lv;
    final tip = lv == null ? null : _tip(c);
    return Scaffold(
      appBar: puzzleAppBar(),
      body: SafeArea(
        top: false,
        child: lv == null
            ? const Center(child: CircularProgressIndicator())
            : Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Column(
                  children: [
                    PuzzleStatus(level: level, best: progress.starsFor(level), hints: _hints),
                    const SizedBox(height: 18),
                    _target(lv, c),
                    const SizedBox(height: 14),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      child: tip == null ? const SizedBox(width: double.infinity) : tip,
                    ),
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Wrap(
                                alignment: WrapAlignment.center,
                                spacing: 12,
                                runSpacing: 12,
                                children: [for (final t in _tiles) _tile(t, lv, c)],
                              ),
                              const SizedBox(height: 18),
                              for (final s in _steps)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text(
                                    '${s.a} ${s.op.symbol} ${s.b} = ${s.result}',
                                    style: ewText(14, 520, color: c.muted),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: _won
                          ? WinCard(
                              key: const ValueKey('won'),
                              stars: _wonStars,
                              text: hintWinText(_hints),
                              onNext: () => loadLevel(level + 1),
                              onReplay: () {
                                setState(() => _hints = 0);
                                _restart();
                              },
                            )
                          : Column(
                              key: const ValueKey('play'),
                              children: [
                                _ops(c),
                                const SizedBox(height: 10),
                                PuzzleControls(
                                  onUndo: _history.isEmpty ? null : _undo,
                                  onRestart: _history.isEmpty ? null : _restart,
                                  onHint: _showHint,
                                ),
                              ],
                            ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _target(MakeNumberLevel lv, EwColors c) {
    final col = _won ? c.good : c.warn;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
      decoration: BoxDecoration(color: col.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(40)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_won ? Icons.check_circle_rounded : Icons.flag_rounded, color: col),
          const SizedBox(width: 10),
          Text('Make ', style: ewText(16, 520, color: c.text)),
          Text('${lv.target}', style: ewText(30, 800, color: col, height: 1)),
        ],
      ),
    );
  }

  Widget _tile(_Tile t, MakeNumberLevel lv, EwColors c) {
    final selected = _first == t.id;
    final h = _hint;
    final hinted = h != null && (t.value == h.a || t.value == h.b);
    final done = _won && t.value == lv.target;
    final border = done ? c.good : (selected ? c.warn : (hinted ? c.warn.withValues(alpha: 0.6) : c.surfaceHigh));
    return TweenAnimationBuilder<double>(
      key: ValueKey(t.id),
      tween: Tween(begin: 0.6, end: 1),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutBack,
      builder: (context, s, child) => Transform.scale(scale: s, child: child),
      child: AnimatedSlide(
        offset: selected ? const Offset(0, -0.08) : Offset.zero,
        duration: const Duration(milliseconds: 160),
        child: Material(
          color: done ? c.good.withValues(alpha: 0.2) : c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: border, width: selected || done ? 3 : 2),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => _tapTile(t),
            child: SizedBox(
              width: 76,
              height: 76,
              child: Center(
                child: FittedBox(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text('${t.value}', style: ewText(30, 780, width: 85, color: c.text)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _ops(EwColors c) {
    final on = _first != null && !_won;
    return Row(
      children: [
        for (final op in Op.values)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Material(
                color: _op == op
                    ? c.warn.withValues(alpha: 0.3)
                    : (_hint?.op == op ? c.warn.withValues(alpha: 0.15) : c.surfaceHigh),
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: on
                      ? () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _op = _op == op ? null : op;
                            _error = null;
                          });
                        }
                      : null,
                  child: SizedBox(
                    height: 52,
                    child: Center(
                      child: Text(
                        op.symbol,
                        style: ewText(26, 700, color: on ? c.text : c.muted.withValues(alpha: 0.45)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
