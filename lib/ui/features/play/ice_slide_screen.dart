import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/games_repository.dart';
import '../../../domain/puzzles/ice_slide.dart';
import '../../../domain/puzzles/progress.dart';
import '../../core/theme.dart';
import '../focus/scene_tools.dart';
import 'game_scene.dart';
import 'ice_scene.dart';
import 'puzzle_common.dart';

/// Ice Slide: swipe to slide until something stops you; come to rest ON the flag.
/// Endless levels from domain/puzzles/ice_slide.dart; stars per level saved in GamesRepository;
/// drawn by ice_scene.dart.
class IceSlideScreen extends StatefulWidget {
  const IceSlideScreen({super.key});

  @override
  State<IceSlideScreen> createState() => _IceSlideScreenState();
}

class _IceSlideScreenState extends State<IceSlideScreen> with EndlessPuzzle<IceSlideScreen>, GameLoop<IceSlideScreen> {
  IceLevel? _lv;

  /// The last level loaded: its board stays on screen while the next one is made.
  IceLevel? _drawn;
  IceStage? _stage;
  bool _ready = false; // shaders loaded, or known not to run here
  ui.FragmentShader? _lake;
  ui.FragmentShader? _light;
  ui.FragmentShader? _piece;

  int _pos = 0;
  int _broken = 0; // cracked cells that have given way (bit per IceBoard.cracks)
  int _moves = 0;
  final _history = <(int, int)>[]; // (position, broken) before each move
  bool _usedHint = false;
  Dir? _hint;
  bool _stuck = false;
  bool _won = false;

  /// The win has had its moment: show the card.
  bool _card = false;
  int _wonStars = 0;
  bool _busy = false; // a slide or a fall is playing

  Offset _drag = Offset.zero;

  @override
  String get starsKey => GamesRepository.iceStars;

  @override
  String get gameTitle => 'Ice Slide';

  @override
  List<(IconData, String)> get howTo => const [
        (Icons.swipe_rounded, 'Swipe (or use the arrows) to slide. On ice you keep sliding until something stops you.'),
        (Icons.flag_rounded, 'Come to rest ON the flag. Sliding over it doesn\'t count, so find something to stop against.'),
        (Icons.landscape_rounded, 'Rocks and the edge stop you just before them.'),
        (Icons.ac_unit_rounded, 'Snow is sticky: you stop on it. (From level ${IceIntro.snow}.)'),
        (Icons.circle, 'Holes: slide over one and you fall back to the start. (From level ${IceIntro.holes}.)'),
        (Icons.turn_right_rounded, 'Arrows turn you to face their way, and you keep sliding. (From level ${IceIntro.arrows}.)'),
        (Icons.texture_rounded, 'Cracked ice holds once. After you leave it, it\'s a hole. (From level ${IceIntro.cracks}.)'),
        (Icons.star_rounded, '3 stars at par (the fewest moves possible). A hint caps it at 2.'),
      ];

  @override
  void initState() {
    super.initState();
    _loadShaders();
  }

  Future<void> _loadShaders() async {
    final lake = await loadShader('shaders/frozen_lake.frag');
    final light = await loadShader('shaders/ice_light.frag');
    final piece = await loadShader('shaders/ice_piece.frag');
    if (!mounted) {
      for (final s in [lake, light, piece]) {
        s?.dispose();
      }
      return;
    }
    setState(() {
      _ready = true;
      _lake = lake;
      _light = light;
      _piece = piece;
    });
  }

  @override
  void dispose() {
    _lake?.dispose();
    _light?.dispose();
    _piece?.dispose();
    super.dispose();
  }

  @override
  bool step(double dt) {
    final stage = _stage;
    if (stage == null) return false;
    final moving = stage.step(dt);
    if (_won && !_card && (stage.won ?? 0) > 0.7) setState(() => _card = true);
    return moving;
  }

  @override
  Future<void> loadLevel(int next) async {
    setState(() {
      _lv = null;
      level = next;
    });
    // Generation takes a few milliseconds; a background isolate keeps even slow phones smooth.
    final lv = await compute(IceGenerator.generate, next);
    if (!mounted || next != level) return;
    setState(() {
      _lv = _drawn = lv;
      _stage = IceStage(lv.board, lv.start);
      _pos = lv.start;
      _broken = 0;
      _moves = 0;
      _history.clear();
      _usedHint = false;
      _hint = null;
      _stuck = false;
      _won = _card = false;
      _busy = false;
    });
    wake();
  }

  void _move(Dir d) {
    final lv = _lv;
    if (lv == null || _won || _busy) return;
    final end = lv.board.slide(_pos, d, _broken);
    if (end.cell == _pos && !end.fell && end.broken == _broken) {
      HapticFeedback.selectionClick(); // blocked: nothing happens
      gameSound(context, 'no');
      return;
    }
    HapticFeedback.lightImpact();
    setState(() {
      _history.add((_pos, _broken));
      _moves++;
      _hint = null;
      _busy = true;
    });
    final cells = [_pos, ...end.via, end.cell];
    var far = 0;
    for (var i = 1; i < cells.length; i++) {
      far += lv.board.manhattan(cells[i - 1], cells[i]);
    }
    gameSound(context, 'slide', rate: 0.75 / IceStage.seconds(far));
    _stage!.slide(
      _pos,
      end,
      d,
      _broken,
      onCrack: () => gameSound(context, 'crack'),
      onDone: () {
        if (end.fell) {
          _fall(lv);
          return;
        }
        gameSound(context, 'thud');
        setState(() {
          _pos = end.cell;
          _broken = end.broken;
          _busy = false;
          _stuck = end.cell != lv.goal && lv.board.solve(_pos, _broken) == null;
        });
        if (end.cell == lv.goal) _win(lv);
      },
    );
    wake();
  }

  void _fall(IceLevel lv) {
    HapticFeedback.heavyImpact();
    gameSound(context, 'splash');
    _stage!.fall(() {
      _stage!.place(lv.start, 0);
      setState(() {
        _pos = lv.start;
        _broken = 0; // a fresh start: the cracked ice is whole again
        _history.clear();
        _busy = false;
        _stuck = false;
      });
    });
  }

  Future<void> _win(IceLevel lv) async {
    HapticFeedback.mediumImpact();
    gameSound(context, 'win');
    _stage!.celebrate();
    final stars = parStars(_moves, lv.par, usedHint: _usedHint);
    setState(() {
      _won = true;
      _wonStars = stars;
    });
    await saveStars(lv.level, stars);
  }

  void _undo() {
    if (_history.isEmpty || _busy || _won) return;
    final (pos, broken) = _history.removeLast();
    setState(() {
      _pos = pos;
      _broken = broken;
      _moves = max(0, _moves - 1);
      _hint = null;
      _stuck = false;
    });
    _stage!.place(pos, broken, glide: true);
    wake();
  }

  void _restart() {
    final lv = _lv;
    if (lv == null || _busy) return;
    setState(() {
      _pos = lv.start;
      _broken = 0;
      _moves = 0;
      _history.clear();
      _hint = null;
      _stuck = false;
      _won = _card = false;
    });
    _stage!.place(lv.start, 0, clean: true);
    wake();
  }

  void _showHint() {
    final lv = _lv;
    if (lv == null || _busy || _won) return;
    final sol = lv.board.solve(_pos, _broken);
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

  /// One-line tip: rules early on, new tiles the first time they appear, stuck, hint.
  Widget? _tip(EwColors c) {
    if (_stuck) {
      return PuzzleTip(text: 'No way to the flag from here. Undo or restart.', icon: Icons.block_rounded, color: c.bad);
    }
    if (_hint != null) {
      return PuzzleTip(text: 'Try sliding ${_hint!.name}.', icon: Icons.lightbulb_rounded, color: c.warn);
    }
    if (_moves > 0) return null;
    if (level <= 2) {
      return const PuzzleTip(text: 'Slide until something stops you. Stop ON the flag.', icon: Icons.info_outline_rounded);
    }
    return switch (level) {
      IceIntro.snow => const PuzzleTip(text: 'New: snow. You stop on it.', icon: Icons.ac_unit_rounded),
      IceIntro.holes => const PuzzleTip(text: 'New: holes. Slide over one and you\'re back at the start.', icon: Icons.warning_amber_rounded),
      IceIntro.arrows => const PuzzleTip(text: 'New: arrows. They turn you and you keep sliding.', icon: Icons.turn_right_rounded),
      IceIntro.cracks => const PuzzleTip(text: 'New: cracked ice. It holds once, then it\'s a hole.', icon: Icons.texture_rounded),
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
          : SceneFit(builder: (size, padding) => _scene(lv, size, padding)),
    );
  }

  Widget _scene(IceLevel lv, Size size, EdgeInsets padding) {
    final c = context.ew;
    final l = IceLayout(size: size, padding: padding, columns: lv.width, rows: lv.height);
    return Stack(
      children: [
        Positioned.fill(
          child: StillPicture(
            painter: FrozenLakePainter(layout: l, board: lv.board, lake: _lake, piece: _piece),
            id: (lv.level, l.board),
            color: const Color(0xFF0B1426),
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
                painter: IcePainter(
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
                      ArrowPad(onMove: _move, hint: _hint),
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

  void _restartAfterWin() {
    setState(() => _usedHint = false); // a fresh try can earn 3 stars again
    _restart();
  }
}
