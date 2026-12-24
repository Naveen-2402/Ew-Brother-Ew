import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/games_repository.dart';
import '../../../domain/puzzles/progress.dart';
import '../../../domain/puzzles/towers.dart';
import '../../core/theme.dart';
import '../focus/scene_tools.dart';
import 'game_scene.dart';
import 'puzzle_common.dart';
import 'town_scene.dart';

/// Towers: fill the grid so every row and column has each height once, and the edge numbers
/// match how many towers you can see from there. Tap a cell, then a number. Notes mode puts
/// small pencil marks instead. The picture is in town_scene.dart. Endless levels from
/// domain/puzzles/towers.dart.
class TowersScreen extends StatefulWidget {
  const TowersScreen({super.key});

  @override
  State<TowersScreen> createState() => _TowersScreenState();
}

class _TowersScreenState extends State<TowersScreen> with EndlessPuzzle<TowersScreen>, GameLoop<TowersScreen> {
  TowersPuzzle? _p;

  /// The last level loaded: its town stays on screen while the next one is made.
  TowersPuzzle? _drawn;
  TownStage? _stage;
  bool _ready = false; // shaders loaded, or known not to run here
  ui.FragmentShader? _ground;
  ui.FragmentShader? _tower;
  List<int> _grid = const [];
  List<int> _notes = const []; // bit v set = pencil mark v
  final _history = <(List<int>, List<int>)>[];
  int? _selected;
  bool _notesMode = false;
  int _hints = 0;
  bool _won = false;

  /// The win has had its moment: show the card.
  bool _card = false;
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
  void initState() {
    super.initState();
    _loadShaders();
  }

  Future<void> _loadShaders() async {
    final ground = await loadShader('shaders/town_ground.frag');
    final tower = await loadShader('shaders/tower.frag');
    if (!mounted) {
      ground?.dispose();
      tower?.dispose();
      return;
    }
    setState(() {
      _ready = true;
      _ground = ground;
      _tower = tower;
    });
  }

  @override
  void dispose() {
    _ground?.dispose();
    _tower?.dispose();
    super.dispose();
  }

  @override
  bool step(double dt) {
    final stage = _stage;
    if (stage == null) return false;
    final moving = stage.step(dt);
    if (_won && !_card && (stage.won ?? 0) > 2.0) setState(() => _card = true);
    return moving;
  }

  /// Tells the picture what stands where, what's selected and what clashes, and moves it.
  void _show() {
    final p = _p;
    if (p == null) return;
    _stage!
      ..selected = _selected
      ..clashes = _clashes(p);
    wake();
  }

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
      _p = _drawn = p;
      _stage = TownStage(p.n)..set(p.givens, atOnce: true);
      _grid = List.of(p.givens);
      _notes = List<int>.filled(p.n * p.n, 0);
      _history.clear();
      _selected = null;
      _notesMode = false;
      _hints = 0;
      _won = _card = false;
    });
    _show();
  }

  void _select(int i) {
    if (_won || _p == null) return;
    HapticFeedback.selectionClick();
    setState(() => _selected = _selected == i ? null : i);
    _show();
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
    if (!_notesMode) _built(i);
    _checkWin(p);
  }

  /// Lot [i] changed: the building rises, or is gone. Taller ones land deeper.
  void _built(int i) {
    final v = _grid[i];
    gameSound(context, v == 0 ? 'thud' : 'place', rate: v == 0 ? 1.2 : 1.28 - 0.08 * v);
    _stage!.set(_grid);
    _show();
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
    _built(i);
  }

  void _checkWin(TowersPuzzle p) {
    for (var i = 0; i < _grid.length; i++) {
      if (_grid[i] != p.solution[i]) return;
    }
    HapticFeedback.mediumImpact();
    gameSound(context, 'win');
    final stars = hintStars(_hints);
    setState(() {
      _won = true;
      _wonStars = stars;
      _selected = null;
    });
    _stage!.celebrate();
    _show();
    saveStars(p.level, stars);
  }

  void _undo() {
    if (_history.isEmpty || _won) return;
    final (g, n) = _history.removeLast();
    setState(() {
      _grid = g;
      _notes = n;
    });
    _stage!.set(_grid);
    _show();
  }

  void _restart() {
    final p = _p;
    if (p == null) return;
    setState(() {
      _grid = List.of(p.givens);
      _notes = List<int>.filled(p.n * p.n, 0);
      _history.clear();
      _won = _card = false;
    });
    _stage!.set(_grid);
    _show();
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
    _built(t);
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
    final p = _drawn;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: puzzleAppBar(clear: true),
      body: p == null || !_ready
          ? const Center(child: CircularProgressIndicator())
          : SceneFit(builder: (size, padding) => _scene(p, size, padding)),
    );
  }

  Widget _scene(TowersPuzzle p, Size size, EdgeInsets padding) {
    final c = context.ew;
    final n = p.n;
    final l = TownLayout(size: size, padding: padding, n: n);
    const sides = ['from the top, column', 'from the right, row', 'from the bottom, column', 'from the left, row'];
    return Stack(
      children: [
        Positioned.fill(
          child: StillPicture(
            painter: TownGroundPainter(layout: l, ground: _ground),
            id: (n, l.lots),
            color: const Color(0xFF12162A),
          ),
        ),
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: TownPainter(
                stage: _stage!,
                layout: l,
                clues: p.clues,
                clueState: [for (var i = 0; i < p.clues.length; i++) _clueState(p, i)],
                givens: p.givens,
                notes: _notes,
                tower: _tower,
                time: () => time,
                repaint: frame,
              ),
            ),
          ),
        ),
        // The signs are painted: these are for screen readers.
        for (var i = 0; i < p.clues.length; i++)
          if (p.clues[i] != 0)
            Positioned.fromRect(
              rect: Rect.fromCircle(center: l.sign(i), radius: l.cell * 0.3),
              child: Semantics(label: '${p.clues[i]} seen ${sides[i ~/ n]} ${i % n + 1}'),
            ),
        // Front rows last: a tall building is touched before the lot behind it.
        for (var i = 0; i < n * n; i++)
          Positioned.fromRect(
            rect: l.touch(i, _grid[i]),
            child: Semantics(
              button: true,
              selected: _selected == i,
              label: 'Row ${i ~/ n + 1}, column ${i % n + 1}: ${_grid[i] == 0 ? 'empty' : _grid[i]}',
              child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _select(i)),
            ),
          ),
        Positioned(
          left: 16,
          right: 16,
          top: padding.top + 4,
          child: Column(
            children: [
              PuzzleStatus(level: level, best: progress.starsFor(level), hints: _hints),
              const SizedBox(height: 8),
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                child: _tip(c) ?? const SizedBox(width: double.infinity),
              ),
            ],
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: padding.bottom + 12,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: _card
                ? WinCard(
                    key: const ValueKey('won'),
                    stars: _wonStars,
                    text: hintWinText(_hints),
                    onNext: () {
                      if (_p != null) loadLevel(level + 1); // not twice while it loads
                    },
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
                        onUndo: _history.isEmpty || _won ? null : _undo,
                        onRestart: _history.isEmpty || _won ? null : _restart,
                        onHint: _won ? null : _hint,
                      ),
                    ],
                  ),
          ),
        ),
      ],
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
