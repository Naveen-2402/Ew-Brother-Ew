import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/games_repository.dart';
import '../../../domain/puzzles/ice_slide.dart';
import '../../../domain/puzzles/progress.dart';
import '../../core/theme.dart';
import 'puzzle_common.dart';

/// Ice Slide: swipe to slide until something stops you; come to rest ON the flag.
/// Endless levels from domain/puzzles/ice_slide.dart; stars per level saved in GamesRepository.
class IceSlideScreen extends StatefulWidget {
  const IceSlideScreen({super.key});

  @override
  State<IceSlideScreen> createState() => _IceSlideScreenState();
}

class _IceSlideScreenState extends State<IceSlideScreen> with EndlessPuzzle<IceSlideScreen> {
  IceLevel? _lv;

  int _pos = 0;
  int _broken = 0; // cracked cells that have given way (bit per IceBoard.cracks)
  int _moves = 0;
  final _history = <(int, int)>[]; // (position, broken) before each move
  bool _usedHint = false;
  Dir? _hint;
  bool _stuck = false;
  bool _falling = false;
  bool _won = false;
  int _wonStars = 0;
  int _slideMs = 0;
  bool _busy = false; // a slide is animating
  Timer? _after;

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
  void dispose() {
    _after?.cancel();
    super.dispose();
  }

  @override
  Future<void> loadLevel(int next) async {
    _after?.cancel();
    setState(() {
      _lv = null;
      level = next;
    });
    // Generation takes a few milliseconds; a background isolate keeps even slow phones smooth.
    final lv = await compute(IceGenerator.generate, next);
    if (!mounted || next != level) return;
    setState(() {
      _lv = lv;
      _pos = lv.start;
      _broken = 0;
      _moves = 0;
      _history.clear();
      _usedHint = false;
      _hint = null;
      _stuck = false;
      _falling = false;
      _won = false;
      _busy = false;
      _slideMs = 0;
    });
  }

  void _move(Dir d) {
    final lv = _lv;
    if (lv == null || _won || _busy) return;
    final end = lv.board.slide(_pos, d, _broken);
    if (end.cell == _pos && !end.fell && end.broken == _broken) {
      HapticFeedback.selectionClick(); // blocked: nothing happens
      return;
    }
    HapticFeedback.lightImpact();
    setState(() {
      _history.add((_pos, _broken));
      _moves++;
      _hint = null;
      _busy = true;
    });
    // Slide leg by leg: an arrow turns you, so the path can have corners.
    _slideLegs([...end.via, end.cell], () {
      if (end.fell) {
        _fall(lv);
      } else if (end.cell == lv.goal) {
        setState(() => _broken = end.broken);
        _win(lv);
      } else {
        setState(() {
          _broken = end.broken;
          _busy = false;
          _stuck = lv.board.solve(_pos, _broken) == null;
        });
      }
    });
  }

  void _slideLegs(List<int> stops, VoidCallback done) {
    final lv = _lv!;
    if (stops.isEmpty) {
      done();
      return;
    }
    final next = stops.first;
    final ms = (70 * lv.board.manhattan(_pos, next)).clamp(110, 460);
    setState(() {
      _slideMs = ms;
      _pos = next;
    });
    _after?.cancel();
    _after = Timer(Duration(milliseconds: ms), () {
      if (mounted) _slideLegs(stops.sublist(1), done);
    });
  }

  void _fall(IceLevel lv) {
    HapticFeedback.heavyImpact();
    setState(() => _falling = true);
    _after = Timer(const Duration(milliseconds: 420), () {
      if (!mounted) return;
      setState(() {
        _falling = false;
        _slideMs = 0; // jump back, no slide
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
    final stars = parStars(_moves, lv.par, usedHint: _usedHint);
    setState(() {
      _busy = false;
      _won = true;
      _wonStars = stars;
    });
    await saveStars(lv.level, stars);
  }

  void _undo() {
    if (_history.isEmpty || _busy || _won) return;
    final (pos, broken) = _history.removeLast();
    setState(() {
      _slideMs = 160;
      _pos = pos;
      _broken = broken;
      _moves = max(0, _moves - 1);
      _hint = null;
      _stuck = false;
    });
  }

  void _restart() {
    final lv = _lv;
    if (lv == null || _busy) return;
    _after?.cancel();
    setState(() {
      _slideMs = 0;
      _pos = lv.start;
      _broken = 0;
      _moves = 0;
      _history.clear();
      _hint = null;
      _stuck = false;
      _won = false;
    });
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
    final c = context.ew;
    final lv = _lv;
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
                    PuzzleStatus(level: level, best: progress.starsFor(level), moves: _moves, par: lv.par),
                    const SizedBox(height: 10),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      child: _tip(c) == null
                          ? const SizedBox(width: double.infinity)
                          : Padding(padding: const EdgeInsets.only(bottom: 10), child: _tip(c)),
                    ),
                    Expanded(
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
                        child: Center(child: _board(lv, c)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: _won
                          ? WinCard(
                              key: const ValueKey('won'),
                              stars: _wonStars,
                              text: parWinText(stars: _wonStars, moves: _moves, par: lv.par, usedHint: _usedHint),
                              onNext: () => loadLevel(level + 1),
                              onReplay: _restartAfterWin,
                            )
                          : Column(
                              key: const ValueKey('play'),
                              children: [
                                _Pad(onMove: _move, hint: _hint),
                                const SizedBox(height: 10),
                                PuzzleControls(
                                  onUndo: _history.isEmpty ? null : _undo,
                                  onRestart: _moves == 0 ? null : _restart,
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

  void _restartAfterWin() {
    setState(() => _usedHint = false); // a fresh try can earn 3 stars again
    _restart();
  }

  Widget _board(IceLevel lv, EwColors c) {
    return LayoutBuilder(
      builder: (context, box) {
        final cell = min(box.maxWidth / lv.width, box.maxHeight / lv.height).floorToDouble();
        final w = cell * lv.width;
        final h = cell * lv.height;
        final px = (_pos % lv.width) * cell;
        final py = (_pos ~/ lv.width) * cell;
        return Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: Color.lerp(c.surface, c.shorts, 0.10),
            borderRadius: BorderRadius.circular(cell * 0.3),
            border: Border.all(color: c.shorts.withValues(alpha: 0.25)),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (var i = 0; i < lv.width * lv.height; i++) _tile(lv, i, cell, c),
              // The flag, under the player.
              Positioned(
                left: (lv.goal % lv.width) * cell,
                top: (lv.goal ~/ lv.width) * cell,
                width: cell,
                height: cell,
                child: Padding(
                  padding: EdgeInsets.all(cell * 0.1),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.good.withValues(alpha: _won ? 0.45 : 0.22),
                      borderRadius: BorderRadius.circular(cell * 0.25),
                    ),
                    child: Icon(Icons.flag_rounded, size: cell * 0.55, color: c.good),
                  ),
                ),
              ),
              AnimatedPositioned(
                duration: Duration(milliseconds: _slideMs),
                curve: Curves.easeOutCubic,
                left: px,
                top: py,
                width: cell,
                height: cell,
                child: AnimatedScale(
                  scale: _falling ? 0 : (_won ? 1.12 : 1),
                  duration: Duration(milliseconds: _falling ? 380 : 220),
                  curve: _falling ? Curves.easeInBack : Curves.easeOutBack,
                  child: Padding(
                    padding: EdgeInsets.all(cell * 0.14),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [c.warn, c.insta],
                        ),
                        boxShadow: [
                          BoxShadow(color: c.warn.withValues(alpha: 0.4), blurRadius: cell * 0.25, offset: Offset(0, cell * 0.06)),
                        ],
                      ),
                      child: _hint == null
                          ? null
                          : Icon(_arrow(_hint!), size: cell * 0.45, color: c.onAccent),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _tile(IceLevel lv, int i, double cell, EwColors c) {
    var t = lv.board.tiles[i];
    if (t == Tile.crack && (_broken & (1 << lv.board.cracks.indexOf(i))) != 0) t = Tile.hole; // gave way
    if (t == Tile.ice) return const SizedBox.shrink();
    final pad = cell * (t == Tile.hole ? 0.16 : 0.06);
    final arrow = arrowDir(t);
    final Widget child = switch (t) {
      Tile.rock => DecoratedBox(
          decoration: BoxDecoration(
            color: Color.lerp(c.surfaceHigh, c.muted, 0.35),
            borderRadius: BorderRadius.circular(cell * 0.28),
            border: Border(bottom: BorderSide(color: Colors.black.withValues(alpha: 0.25), width: cell * 0.08)),
          ),
        ),
      Tile.snow => DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.88),
            borderRadius: BorderRadius.circular(cell * 0.3),
          ),
          child: Icon(Icons.ac_unit_rounded, size: cell * 0.45, color: c.shorts),
        ),
      Tile.hole => DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.black.withValues(alpha: 0.55),
            border: Border.all(color: c.bad.withValues(alpha: 0.5), width: 2),
          ),
        ),
      Tile.crack => CustomPaint(painter: _CrackPainter(c.shorts)),
      Tile.arrowUp || Tile.arrowRight || Tile.arrowDown || Tile.arrowLeft => DecoratedBox(
          decoration: BoxDecoration(
            color: c.insta.withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(cell * 0.3),
          ),
          child: Icon(_arrow(arrow!), size: cell * 0.6, color: c.insta),
        ),
      Tile.ice => const SizedBox.shrink(),
    };
    return Positioned(
      left: (i % lv.width) * cell,
      top: (i ~/ lv.width) * cell,
      width: cell,
      height: cell,
      child: Padding(padding: EdgeInsets.all(pad), child: child),
    );
  }
}

IconData _arrow(Dir d) => switch (d) {
      Dir.up => Icons.arrow_upward_rounded,
      Dir.down => Icons.arrow_downward_rounded,
      Dir.left => Icons.arrow_back_rounded,
      Dir.right => Icons.arrow_forward_rounded,
    };

/// Arrow buttons for anyone who prefers tapping to swiping. The hinted one glows.
class _Pad extends StatelessWidget {
  const _Pad({required this.onMove, required this.hint});

  final ValueChanged<Dir> onMove;
  final Dir? hint;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    Widget b(Dir d) {
      final lit = hint == d;
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Material(
            color: lit ? c.warn.withValues(alpha: 0.25) : c.surfaceHigh,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => onMove(d),
              child: SizedBox(
                height: 44,
                child: Icon(_arrow(d), color: lit ? c.warn : c.text, semanticLabel: 'Slide ${d.name}'),
              ),
            ),
          ),
        ),
      );
    }

    return Row(children: [b(Dir.left), b(Dir.up), b(Dir.down), b(Dir.right)]);
  }
}

/// Cracked ice: a few jagged lines on the ice.
class _CrackPainter extends CustomPainter {
  _CrackPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(1.5, size.width * 0.05)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final w = size.width;
    final h = size.height;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.15, h * 0.2)
        ..lineTo(w * 0.42, h * 0.45)
        ..lineTo(w * 0.35, h * 0.62)
        ..lineTo(w * 0.62, h * 0.85)
        ..moveTo(w * 0.42, h * 0.45)
        ..lineTo(w * 0.78, h * 0.32)
        ..moveTo(w * 0.35, h * 0.62)
        ..lineTo(w * 0.12, h * 0.75),
      p,
    );
  }

  @override
  bool shouldRepaint(_CrackPainter oldDelegate) => oldDelegate.color != color;
}
