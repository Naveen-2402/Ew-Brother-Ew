import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/games_repository.dart';
import '../../../domain/puzzles/make_number.dart';
import '../../../domain/puzzles/progress.dart';
import '../../core/theme.dart';
import '../focus/scene_tools.dart';
import 'forge_scene.dart';
import 'game_scene.dart';
import 'puzzle_common.dart';

/// Make the Number: tap a number, an operation, then another number; the two merge into the
/// result. Use every number to land exactly on the target. The picture is in forge_scene.dart.
/// Endless levels from domain/puzzles/make_number.dart.
class MakeNumberScreen extends StatefulWidget {
  const MakeNumberScreen({super.key});

  @override
  State<MakeNumberScreen> createState() => _MakeNumberScreenState();
}

/// A number on the racks. [id] keeps a tile's identity while others merge away; [slot] is its place.
typedef _Tile = ({int id, int slot, int value});

class _MakeNumberScreenState extends State<MakeNumberScreen> with EndlessPuzzle<MakeNumberScreen>, GameLoop<MakeNumberScreen> {
  MakeNumberLevel? _lv;

  /// The last level loaded: its ingots stay on screen while the next one is made.
  MakeNumberLevel? _drawn;
  final _stage = ForgeStage();
  bool _ready = false; // shaders loaded, or known not to run here
  ui.FragmentShader? _room;
  ui.FragmentShader? _fire;
  ui.FragmentShader? _ingot;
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

  /// The win has had its moment: show the card.
  bool _card = false;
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
  void initState() {
    super.initState();
    _loadShaders();
  }

  Future<void> _loadShaders() async {
    final room = await loadShader('shaders/forge_room.frag');
    final fire = await loadShader('shaders/forge_fire.frag');
    final ingot = await loadShader('shaders/ingot.frag');
    if (!mounted) {
      for (final s in [room, fire, ingot]) {
        s?.dispose();
      }
      return;
    }
    setState(() {
      _ready = true;
      _room = room;
      _fire = fire;
      _ingot = ingot;
    });
  }

  @override
  void dispose() {
    _room?.dispose();
    _fire?.dispose();
    _ingot?.dispose();
    super.dispose();
  }

  @override
  bool step(double dt) {
    final moving = _stage.step(dt);
    if (_won && !_card && (_stage.won ?? 0) > 0.9) setState(() => _card = true);
    return moving;
  }

  /// Tells the picture what's chosen and hinted, and moves it.
  void _show() {
    final h = _hint;
    _stage
      ..picked = _first
      ..hinted = h == null ? const {} : {h.a, h.b};
    wake();
  }

  @override
  Future<void> loadLevel(int next) async {
    setState(() {
      _lv = null;
      level = next;
    });
    final lv = await compute(MakeNumberGenerator.generate, next);
    if (!mounted || next != level) return;
    setState(() {
      _lv = _drawn = lv;
      _tiles = _start(lv);
      _steps = const [];
      _history.clear();
      _first = null;
      _op = null;
      _hints = 0;
      _hint = null;
      _error = null;
      _won = _card = false;
    });
    _stage.set(_tiles);
    _show();
  }

  List<_Tile> _start(MakeNumberLevel lv) =>
      [for (var i = 0; i < lv.numbers.length; i++) (id: _nextId++, slot: i, value: lv.numbers[i])];

  void _tapTile(_Tile t) {
    if (_won || _lv == null) return;
    HapticFeedback.selectionClick();
    final first = _first;
    final op = _op;
    setState(() => _error = null);
    if (first == null || first == t.id) {
      setState(() {
        _first = first == t.id ? null : t.id;
        _op = null;
      });
      _show();
      return;
    }
    if (op == null) {
      setState(() => _first = t.id); // switch to this number
      _show();
      return;
    }
    final a = _tiles.firstWhere((x) => x.id == first);
    final r = op.apply(a.value, t.value);
    if (r == null) {
      HapticFeedback.heavyImpact();
      gameSound(context, 'no');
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
    final id = _nextId++;
    setState(() {
      // The result takes the second number's place.
      _tiles = [
        for (final x in _tiles)
          if (x.id == b.id) (id: id, slot: b.slot, value: r) else if (x.id != a.id) x,
      ];
      _steps = [..._steps, (a: a.value, op: op, b: b.value, result: r)];
      _first = null;
      _op = null;
      _hint = null;
    });
    final lv = _lv!;
    final made = _tiles.length == 1 && r == lv.target;
    _stage.fuse(a.id, b.id, id: id, value: r, onHit: () => _hammer(made));
    if (made) {
      final stars = hintStars(_hints);
      setState(() {
        _won = true;
        _wonStars = stars;
      });
      saveStars(lv.level, stars);
    }
    _show();
  }

  /// The blow has landed. [made]: that was the target.
  void _hammer(bool made) {
    if (_lv == null) return; // already on the way to another level
    HapticFeedback.mediumImpact();
    gameSound(context, 'clang', rate: 0.9 + 0.08 * _steps.length);
    if (!made) return;
    gameSound(context, 'win');
    _stage.celebrate();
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
    _stage.set(_tiles);
    _show();
  }

  void _restart() {
    final lv = _lv;
    if (lv == null) return;
    setState(() {
      _tiles = _start(lv);
      _steps = const [];
      _history.clear();
      _first = null;
      _op = null;
      _hint = null;
      _error = null;
      _won = _card = false;
    });
    _stage.set(_tiles);
    _show();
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
    _show();
  }

  Widget? _tip(EwColors c) {
    final lv = _drawn!;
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
    final lv = _drawn;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: puzzleAppBar(clear: true),
      body: lv == null || !_ready
          ? const Center(child: CircularProgressIndicator())
          : SceneFit(minHeight: 660, builder: (size, padding) => _scene(lv, size, padding)),
    );
  }

  Widget _scene(MakeNumberLevel lv, Size size, EdgeInsets padding) {
    final c = context.ew;
    final l = ForgeLayout(size: size, padding: padding, count: lv.numbers.length);
    return Stack(
      children: [
        Positioned.fill(
          child: StillPicture(
            painter: ForgeRoomPainter(layout: l, room: _room),
            id: (lv.numbers.length, l.hearth),
            color: const Color(0xFF1A1114),
          ),
        ),
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: ForgePainter(
                stage: _stage,
                layout: l,
                target: lv.target,
                fire: _fire,
                ingot: _ingot,
                time: () => time,
                repaint: frame,
              ),
            ),
          ),
        ),
        // The plate is painted: this is for screen readers.
        Positioned.fromRect(rect: l.plate, child: Semantics(label: 'Make ${lv.target}')),
        for (final t in _tiles)
          Positioned.fromRect(
            key: ValueKey(t.id),
            rect: Rect.fromCircle(center: l.slots[t.slot], radius: l.half * 1.12),
            child: Semantics(
              button: true,
              selected: _first == t.id,
              label: '${t.value}',
              child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _tapTile(t)),
            ),
          ),
        Positioned(
          left: 16,
          right: 16,
          top: padding.top + 4,
          child: PuzzleStatus(level: level, best: progress.starsFor(level), hints: _hints),
        ),
        Positioned(
          left: 16,
          right: 16,
          top: l.plate.bottom + 8,
          child: AnimatedSize(
            duration: const Duration(milliseconds: 200),
            child: _tip(c) ?? const SizedBox(width: double.infinity),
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
                      if (_lv != null) loadLevel(level + 1); // not twice while it loads
                    },
                    onReplay: () {
                      setState(() => _hints = 0);
                      _restart();
                    },
                  )
                : Column(
                    key: const ValueKey('play'),
                    children: [
                      SizedBox(
                        height: 20,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            [for (final s in _steps) '${s.a} ${s.op.symbol} ${s.b} = ${s.result}'].join('   ·   '),
                            style: ewText(14, 600, color: c.text.withValues(alpha: 0.85)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      _ops(c),
                      const SizedBox(height: 10),
                      PuzzleControls(
                        onUndo: _history.isEmpty || _won ? null : _undo,
                        onRestart: _history.isEmpty || _won ? null : _restart,
                        onHint: _won ? null : _showHint,
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  /// The four operations, as iron keys that heat up when chosen.
  Widget _ops(EwColors c) {
    final on = _first != null && !_won;
    return Row(
      children: [
        for (final op in Op.values)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: _opKey(op, on, c),
            ),
          ),
      ],
    );
  }

  Widget _opKey(Op op, bool on, EwColors c) {
    final hot = _op == op;
    final hinted = _hint?.op == op;
    const ember = Color(0xFFFF8A2E);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: 56,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: hot ? const [Color(0xFFFFA94D), Color(0xFFD9480F)] : const [Color(0xFF4A4955), Color(0xFF25242C)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: hot || hinted ? const Color(0xFFFFD08A) : const Color(0xFF6B6874), width: 1.5),
        boxShadow: [
          const BoxShadow(color: Color(0x99000000), blurRadius: 6, offset: Offset(0, 4)),
          if (hot || hinted) BoxShadow(color: ember.withValues(alpha: hot ? 0.65 : 0.4), blurRadius: 18),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: on
              ? () {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _op = _op == op ? null : op;
                    _error = null;
                  });
                }
              : null,
          child: Center(
            child: Text(
              op.symbol,
              style: ewText(
                28,
                760,
                color: hot ? const Color(0xFF2E0B02) : (on ? const Color(0xFFFFC27A) : c.muted.withValues(alpha: 0.6)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
