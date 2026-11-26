import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/games_repository.dart';
import '../../../domain/puzzles/progress.dart';
import '../../../domain/puzzles/towers.dart';
import '../../core/theme.dart';
import 'puzzle_common.dart';

/// Towers: fill the grid so every row and column has each height once, and the edge numbers
/// match how many towers you can see from there. Tap a cell, then a number. Notes mode puts
/// small pencil marks instead. Endless levels from domain/puzzles/towers.dart.
class TowersScreen extends StatefulWidget {
  const TowersScreen({super.key});

  @override
  State<TowersScreen> createState() => _TowersScreenState();
}

class _TowersScreenState extends State<TowersScreen> with EndlessPuzzle<TowersScreen> {
  TowersPuzzle? _p;
  List<int> _grid = const [];
  List<int> _notes = const []; // bit v set = pencil mark v
  final _history = <(List<int>, List<int>)>[];
  int? _selected;
  bool _notesMode = false;
  int _hints = 0;
  bool _won = false;
  int _wonStars = 0;

  @override
  String get starsKey => GamesRepository.towersStars;

  @override
  String get gameTitle => 'Towers';

  @override
  List<(IconData, String)> get howTo => const [
        (Icons.grid_on_rounded, 'Each row and each column holds every height once (1 up to the grid size).'),
        (Icons.visibility_rounded, 'An edge number says how many towers you see looking in from there. Taller towers hide shorter ones behind them.'),
        (Icons.lightbulb_outline_rounded, 'A 1 means the tallest tower is right next to it. The full size (say 4) means 1, 2, 3, 4 in order.'),
        (Icons.edit_rounded, 'Notes: switch on to pencil in possible heights.'),
        (Icons.star_rounded, 'Every puzzle has exactly one answer. 3 stars without hints.'),
      ];

  @override
  Future<void> loadLevel(int next) async {
    setState(() {
      _p = null;
      level = next;
    });
    // 6x6 levels prove their answer is unique, which can take a moment: off the UI thread.
    final p = await compute(TowersGenerator.generate, next);
    if (!mounted || next != level) return;
    setState(() {
      _p = p;
      _grid = List.of(p.givens);
      _notes = List<int>.filled(p.n * p.n, 0);
      _history.clear();
      _selected = null;
      _notesMode = false;
      _hints = 0;
      _won = false;
    });
  }

  void _remember() => _history.add((List.of(_grid), List.of(_notes)));

  void _enter(int v) {
    final p = _p;
    final i = _selected;
    if (p == null || i == null || _won || p.givens[i] != 0) return;
    HapticFeedback.selectionClick();
    _remember();
    setState(() {
      if (_notesMode) {
        _notes[i] ^= 1 << v;
      } else {
        _grid[i] = _grid[i] == v ? 0 : v;
        if (_grid[i] != 0) _clearNotes(p, i, v);
      }
    });
    _checkWin(p);
  }

  /// A placed height can't be a pencil mark anywhere else in its row or column.
  void _clearNotes(TowersPuzzle p, int i, int v) {
    final r = i ~/ p.n;
    final c = i % p.n;
    for (var k = 0; k < p.n; k++) {
      _notes[r * p.n + k] &= ~(1 << v);
      _notes[k * p.n + c] &= ~(1 << v);
    }
  }

  void _erase() {
    final p = _p;
    final i = _selected;
    if (p == null || i == null || _won || p.givens[i] != 0) return;
    if (_grid[i] == 0 && _notes[i] == 0) return;
    _remember();
    setState(() {
      _grid[i] = 0;
      _notes[i] = 0;
    });
  }

  void _checkWin(TowersPuzzle p) {
    for (var i = 0; i < _grid.length; i++) {
      if (_grid[i] != p.solution[i]) return;
    }
    HapticFeedback.mediumImpact();
    final stars = hintStars(_hints);
    setState(() {
      _won = true;
      _wonStars = stars;
      _selected = null;
    });
    saveStars(p.level, stars);
  }

  void _undo() {
    if (_history.isEmpty || _won) return;
    final (g, n) = _history.removeLast();
    setState(() {
      _grid = g;
      _notes = n;
    });
  }

  void _restart() {
    final p = _p;
    if (p == null) return;
    setState(() {
      _grid = List.of(p.givens);
      _notes = List<int>.filled(p.n * p.n, 0);
      _history.clear();
      _won = false;
    });
  }

  /// Fills the selected cell if it's empty or wrong, otherwise the first such cell.
  void _hint() {
    final p = _p;
    if (p == null || _won) return;
    int? target;
    final sel = _selected;
    if (sel != null && _grid[sel] != p.solution[sel]) {
      target = sel;
    } else {
      for (var i = 0; i < _grid.length; i++) {
        if (_grid[i] != p.solution[i]) {
          target = i;
          break;
        }
      }
    }
    final t = target;
    if (t == null) return;
    _remember();
    setState(() {
      _hints++;
      _grid[t] = p.solution[t];
      _clearNotes(p, t, p.solution[t]);
      _selected = t;
    });
    _checkWin(p);
  }

  /// Cells whose height appears twice in their row or column.
  Set<int> _clashes(TowersPuzzle p) {
    final out = <int>{};
    final n = p.n;
    for (var a = 0; a < n * n; a++) {
      if (_grid[a] == 0) continue;
      for (var b = a + 1; b < n * n; b++) {
        if (_grid[b] != _grid[a]) continue;
        if (a ~/ n == b ~/ n || a % n == b % n) out.addAll([a, b]);
      }
    }
    return out;
  }

  /// null while the line isn't full; otherwise whether it matches its clue.
  bool? _clueState(TowersPuzzle p, int clueIndex) {
    final n = p.n;
    final side = clueIndex ~/ n;
    final k = clueIndex % n;
    final cells = switch (side) {
      0 => [for (var r = 0; r < n; r++) r * n + k], // top: column k downwards
      1 => [for (var c = n - 1; c >= 0; c--) k * n + c], // right: row k leftwards
      2 => [for (var r = n - 1; r >= 0; r--) r * n + k], // bottom: column k upwards
      _ => [for (var c = 0; c < n; c++) k * n + c], // left: row k rightwards
    };
    final line = [for (final i in cells) _grid[i]];
    if (line.contains(0)) return null;
    return visibleCount(line) == p.clues[clueIndex];
  }

  Widget? _tip(EwColors c) {
    if (_won) return null;
    if (_notesMode) return const PuzzleTip(text: 'Notes on: numbers go in as small pencil marks.', icon: Icons.edit_rounded);
    if (_history.isNotEmpty) return null;
    if (level <= 2) {
      return const PuzzleTip(
        text: 'Each row and column has every height once. Edge numbers: how many towers you see from there.',
        icon: Icons.info_outline_rounded,
      );
    }
    return switch (level) {
      9 => const PuzzleTip(text: 'New: 5 x 5 grids.', icon: Icons.grid_on_rounded),
      31 => const PuzzleTip(text: 'New: 6 x 6 grids.', icon: Icons.grid_on_rounded),
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final p = _p;
    final tip = p == null ? null : _tip(c);
    return Scaffold(
      appBar: puzzleAppBar(),
      body: SafeArea(
        top: false,
        child: p == null
            ? const Center(child: CircularProgressIndicator())
            : Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Column(
                  children: [
                    PuzzleStatus(level: level, best: progress.starsFor(level), hints: _hints),
                    const SizedBox(height: 10),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      child: tip == null
                          ? const SizedBox(width: double.infinity)
                          : Padding(padding: const EdgeInsets.only(bottom: 10), child: tip),
                    ),
                    Expanded(child: Center(child: _board(p, c))),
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
                                _pad(p, c),
                                const SizedBox(height: 10),
                                PuzzleControls(
                                  onUndo: _history.isEmpty ? null : _undo,
                                  onRestart: _history.isEmpty ? null : _restart,
                                  onHint: _hint,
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

  Widget _board(TowersPuzzle p, EwColors c) {
    final n = p.n;
    final clash = _clashes(p);
    return LayoutBuilder(
      builder: (context, box) {
        // n cells plus a clue strip on each side.
        // Each cell is drawn at cell * 0.92 with a 0.04 gap on every side.
        final cell = min(box.maxWidth, box.maxHeight) / (n + 2);
        final sel = _selected;
        Widget clue(int index) {
          final v = p.clues[index];
          final ok = _clueState(p, index);
          return SizedBox(
            width: cell,
            height: cell,
            child: Center(
              child: v == 0
                  ? null
                  : Text(
                      '$v',
                      style: ewText(cell * 0.42, 760, color: ok == null ? c.muted : (ok ? c.good : c.bad)),
                    ),
            ),
          );
        }

        Widget square(int i) {
          final v = _grid[i];
          final given = p.givens[i] != 0;
          final isSel = sel == i;
          final inLine = sel != null && (sel ~/ n == i ~/ n || sel % n == i % n);
          final bad = clash.contains(i);
          final fill = v == 0
              ? (inLine ? c.surfaceHigh : c.surface)
              : Color.lerp(c.surface, c.shorts, 0.12 + 0.5 * v / n)!; // taller = deeper
          return GestureDetector(
            onTap: _won
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    setState(() => _selected = isSel ? null : i);
                  },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: cell * 0.92,
              height: cell * 0.92,
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(cell * 0.18),
              ),
              // Drawn on top, so the border never takes room from the number or pencil marks.
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(cell * 0.18),
                border: Border.all(
                  color: isSel ? c.warn : (bad ? c.bad : Colors.transparent),
                  width: isSel || bad ? 2.5 : 0,
                ),
              ),
              child: v != 0
                  ? Center(
                      child: Text(
                        '$v',
                        // Given cells in heavy type, yours in regular.
                        style: ewText(cell * 0.44, given ? 840 : 560, color: bad ? c.bad : c.text),
                      ),
                    )
                  : _notesView(_notes[i], n, cell, c),
            ),
          );
        }

        final size = cell * (n + 2);
        return SizedBox(
          width: size,
          height: size,
          child: Column(
            children: [
              Row(children: [SizedBox(width: cell), for (var k = 0; k < n; k++) clue(k), SizedBox(width: cell)]),
              for (var r = 0; r < n; r++)
                Row(
                  children: [
                    clue(3 * n + r),
                    for (var k = 0; k < n; k++)
                      Padding(padding: EdgeInsets.all(cell * 0.04), child: square(r * n + k)),
                    clue(n + r),
                  ],
                ),
              Row(children: [SizedBox(width: cell), for (var k = 0; k < n; k++) clue(2 * n + k), SizedBox(width: cell)]),
            ],
          ),
        );
      },
    );
  }

  /// Pencil marks in a small grid inside the cell.
  Widget? _notesView(int mask, int n, double cell, EwColors c) {
    if (mask == 0) return null;
    final per = n <= 4 ? 2 : 3;
    return Padding(
      padding: EdgeInsets.all(cell * 0.06), // fits inside the 0.92 cell: 0.12 + 0.78
      child: Wrap(
        alignment: WrapAlignment.center,
        children: [
          for (var v = 1; v <= n; v++)
            SizedBox(
              width: (cell * 0.78) / per,
              height: (cell * 0.78) / per,
              child: Center(
                child: (mask & (1 << v)) == 0
                    ? null
                    : Text('$v', style: ewText(cell * 0.2, 600, color: c.muted, height: 1)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _pad(TowersPuzzle p, EwColors c) {
    final i = _selected;
    final editable = i != null && p.givens[i] == 0;
    Widget key(Widget child, VoidCallback? onTap, {bool lit = false}) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Material(
              color: lit ? c.warn.withValues(alpha: 0.25) : c.surfaceHigh,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: onTap,
                child: SizedBox(height: 48, child: Center(child: child)),
              ),
            ),
          ),
        );
    return Row(
      children: [
        for (var v = 1; v <= p.n; v++)
          key(
            Text('$v', style: ewText(20, 720, color: editable ? c.text : c.muted.withValues(alpha: 0.5))),
            editable ? () => _enter(v) : null,
          ),
        key(Icon(Icons.backspace_outlined, color: editable ? c.text : c.muted.withValues(alpha: 0.5), semanticLabel: 'Erase'),
            editable ? _erase : null),
        key(
          Icon(Icons.edit_rounded, color: _notesMode ? c.warn : c.text, semanticLabel: 'Notes'),
          () => setState(() => _notesMode = !_notesMode),
          lit: _notesMode,
        ),
      ],
    );
  }
}
