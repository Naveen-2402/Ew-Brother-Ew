import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/games_repository.dart';
import '../../../domain/puzzles/ice_slide.dart' show Dir;
import '../../../domain/puzzles/progress.dart';
import '../../../domain/puzzles/twin_walkers.dart';
import '../../core/theme.dart';
import '../focus/scene_tools.dart';
import 'game_scene.dart';
import 'puzzle_common.dart';
import 'twin_scene.dart';

/// Twin Walkers: one swipe moves both spirits; the lower one mirrors. Use walls to hold one back.
/// The picture is in twin_scene.dart. Endless levels from domain/puzzles/twin_walkers.dart; stars per level saved in GamesRepository.
class TwinWalkersScreen extends StatefulWidget {
  const TwinWalkersScreen({super.key});

  @override
  State<TwinWalkersScreen> createState() => _TwinWalkersScreenState();
}

class _TwinWalkersScreenState extends State<TwinWalkersScreen> with EndlessPuzzle<TwinWalkersScreen>, GameLoop<TwinWalkersScreen> {
  TwinLevel? _lv;

  /// The last level loaded: its boards stay on screen while the next one is made.
  TwinLevel? _drawn;
  TwinStage? _stage;
  bool _ready = false; // shaders loaded, or known not to run here
  ui.FragmentShader? _garden;
  ui.FragmentShader? _light;
  ui.FragmentShader? _piece;

  int _top = 0;
  int _bottom = 0;
  int _moves = 0;
  final _history = <(int, int)>[];
  bool _usedHint = false;
  Dir? _hint;
  bool _stuck = false;
  bool _won = false;

  /// The win has had its moment: show the card.
  bool _card = false;
  int _wonStars = 0;

  Offset _drag = Offset.zero;

  @override
  String get starsKey => GamesRepository.twinStars;

  @override
  String get gameTitle => 'Twin Walkers';

  @override
  List<(IconData, String)> get howTo => const [
        (Icons.swipe_rounded, 'Swipe (or use the arrows). Both spirits move one step at the same time.'),
        (Icons.swap_horiz_rounded, 'The moon spirit is a mirror: when the fire goes left, it goes right. Up and down stay the same.'),
        (Icons.adjust_rounded, 'Get both onto their rings at the same time.'),
        (Icons.crop_square_rounded, 'A wall or the edge holds one back while the other still moves. That\'s how you line them up.'),
        (Icons.circle, 'Pits and whirlpools: if either would step into one, neither moves. (From level ${TwinIntro.pits}.)'),
        (Icons.screen_rotation_rounded, 'Some ponds are upside down: then every way flips. (From level ${TwinIntro.upsideDown}.)'),
        (Icons.star_rounded, '3 stars at par (the fewest moves possible). A hint caps it at 2.'),
      ];

  @override
  void initState() {
    super.initState();
    _loadShaders();
  }

  Future<void> _loadShaders() async {
    final garden = await loadShader('shaders/twin_garden.frag');
    final light = await loadShader('shaders/twin_light.frag');
    final piece = await loadShader('shaders/twin_piece.frag');
    if (!mounted) {
      for (final s in [garden, light, piece]) {
        s?.dispose();
      }
      return;
    }
    setState(() {
      _ready = true;
      _garden = garden;
      _light = light;
      _piece = piece;
    });
  }

  @override
  void dispose() {
    _garden?.dispose();
    _light?.dispose();
    _piece?.dispose();
    super.dispose();
  }

  @override
  bool step(double dt) {
    final stage = _stage;
    if (stage == null) return false;
    final moving = stage.step(dt);
    if (_won && !_card && (stage.won ?? 0) > 1.0) setState(() => _card = true);
    return moving;
  }

  @override
  Future<void> loadLevel(int next) async {
    setState(() {
      _lv = null;
      level = next;
    });
    final lv = await compute(TwinGenerator.generate, next);
    if (!mounted || next != level) return;
    setState(() {
      _lv = _drawn = lv;
      _stage = TwinStage(lv.boards, lv.topStart, lv.bottomStart);
      _usedHint = false; // a new level starts with full stars possible
      _reset(lv);
    });
    wake();
  }

  void _reset(TwinLevel lv) {
    _top = lv.topStart;
    _bottom = lv.bottomStart;
    _moves = 0;
    _history.clear();
    _hint = null;
    _stuck = false;
    _won = _card = false;
  }

  void _move(Dir d) {
    final lv = _lv;
    if (lv == null || _won) return;
    final m = lv.boards.move(_top, _bottom, d);
    if (m.pit || (m.top == _top && m.bottom == _bottom)) {
      // A pit, or both held back: nothing moves.
      HapticFeedback.selectionClick();
      gameSound(context, 'no');
      _stage!.refuse(d);
      wake();
      return;
    }
    if (m.top == _top || m.bottom == _bottom) {
      HapticFeedback.lightImpact();
      gameSound(context, 'thud');
    }
    gameSound(context, 'step');
    setState(() {
      _history.add((_top, _bottom));
      _top = m.top;
      _bottom = m.bottom;
      _moves++;
      _hint = null;
    });
    final solved = lv.boards.solved(_top, _bottom);
    _stage!.play(_top, _bottom, d, onDone: solved ? _land : null);
    if (solved) {
      _win(lv);
    } else {
      setState(() => _stuck = lv.boards.solve(_top, _bottom) == null);
    }
    wake(); // last: with animations off it plays to the end right here
  }

  /// Both are on their rings: now the light joins them.
  void _land() {
    if (_lv == null) return; // already on the way to another level
    HapticFeedback.mediumImpact();
    gameSound(context, 'win');
    _stage!.celebrate();
  }

  Future<void> _win(TwinLevel lv) async {
    final stars = parStars(_moves, lv.par, usedHint: _usedHint);
    setState(() {
      _won = true;
      _wonStars = stars;
    });
    await saveStars(lv.level, stars);
  }

  void _undo() {
    if (_history.isEmpty || _won) return;
    final (top, bottom) = _history.removeLast();
    setState(() {
      _top = top;
      _bottom = bottom;
      _moves = max(0, _moves - 1);
      _hint = null;
      _stuck = false;
    });
    _stage!.place(top, bottom);
    wake();
  }

  void _restart() {
    final lv = _lv;
    if (lv == null) return;
    setState(() => _reset(lv));
    _stage!.place(lv.topStart, lv.bottomStart);
    wake();
  }

  void _restartAfterWin() {
    setState(() => _usedHint = false); // a fresh try can earn 3 stars again
    _restart();
  }

  void _showHint() {
    final lv = _lv;
    if (lv == null || _won) return;
    final sol = lv.boards.solve(_top, _bottom);
    setState(() {
      if (sol == null || sol.isEmpty) {
        _stuck = true;
      } else {
        _hint = sol.first;
        _usedHint = true;
      }
    });
    wake();
  }

  Widget? _tip(EwColors c) {
    if (_stuck) {
      return PuzzleTip(text: 'They can\'t both reach their rings from here. Undo or restart.', icon: Icons.block_rounded, color: c.bad);
    }
    if (_hint != null) {
      return PuzzleTip(text: 'Try swiping ${_hint!.name}.', icon: Icons.lightbulb_rounded, color: c.warn);
    }
    if (_moves > 0) return null;
    if (level <= 2) {
      return const PuzzleTip(text: 'Both move together; the moon mirrors left and right. Walls hold one back.', icon: Icons.info_outline_rounded);
    }
    return switch (level) {
      TwinIntro.bigger => const PuzzleTip(text: 'Bigger boards from here.', icon: Icons.open_in_full_rounded),
      TwinIntro.pits => const PuzzleTip(text: 'New: pits. If either would step in, neither moves.', icon: Icons.warning_amber_rounded),
      TwinIntro.upsideDown => const PuzzleTip(text: 'New: the pond is upside down. Every way flips.', icon: Icons.screen_rotation_rounded),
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
          : SceneFit(minHeight: 640, builder: (size, padding) => _scene(lv, size, padding)),
    );
  }

  Widget _scene(TwinLevel lv, Size size, EdgeInsets padding) {
    final c = context.ew;
    final b = lv.boards;
    final l = TwinLayout(size: size, padding: padding, columns: b.width, rows: b.height);
    return Stack(
      children: [
        Positioned.fill(
          child: StillPicture(
            painter: TwinGardenPainter(layout: l, boards: b, garden: _garden, piece: _piece),
            id: (lv.level, l.upper),
            color: const Color(0xFF0B0C1C),
          ),
        ),
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) => _drag = Offset.zero,
            onPanUpdate: (d) => _drag += d.delta,
            onPanEnd: (_) {
              final o = _drag;
              if (o.distance < 18) return;
              if (o.dx.abs() > o.dy.abs()) {
                _move(o.dx > 0 ? Dir.right : Dir.left);
              } else {
                _move(o.dy > 0 ? Dir.down : Dir.up);
              }
            },
            child: RepaintBoundary(
              child: CustomPaint(
                painter: TwinPainter(
                  stage: _stage!,
                  layout: l,
                  light: _light,
                  piece: _piece,
                  hint: _hint,
                  time: () => time,
                  repaint: frame,
                ),
              ),
            ),
          ),
        ),
        if (!_won)
          Positioned(
            left: 16,
            right: 16,
            top: l.shore - 12,
            height: 24,
            child: IgnorePointer(child: Center(child: FittedBox(child: _rule(b.mirror == TwinMirror.upsideDown, c)))),
          ),
        Positioned(
          left: 16,
          right: 16,
          top: padding.top + 4,
          child: Column(
            children: [
              PuzzleStatus(level: level, best: progress.starsFor(level), moves: _moves, par: lv.par),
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
                    text: parWinText(stars: _wonStars, moves: _moves, par: lv.par, usedHint: _usedHint),
                    onNext: () {
                      if (_lv != null) loadLevel(level + 1); // not twice while it loads
                    },
                    onReplay: _restartAfterWin,
                  )
                : Column(
                    key: const ValueKey('play'),
                    children: [
                      ArrowPad(onMove: _move, hint: _hint, verb: 'Swipe'),
                      const SizedBox(height: 10),
                      PuzzleControls(
                        onUndo: _history.isEmpty || _won ? null : _undo,
                        onRestart: _moves == 0 || _won ? null : _restart,
                        onHint: _won ? null : _showHint,
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  /// The mirror rule, on the shore between the boards.
  Widget _rule(bool upsideDown, EwColors c) {
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: const Color(0xD90B0C1C),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x4D9AD4FF)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(upsideDown ? Icons.screen_rotation_rounded : Icons.swap_horiz_rounded, size: 15, color: c.warn),
          const SizedBox(width: 6),
          Text(
            upsideDown ? 'Upside down: every way flips' : 'Mirror: left and right swap',
            style: ewText(12.5, 600, color: c.text),
          ),
        ],
      ),
    );
  }
}
