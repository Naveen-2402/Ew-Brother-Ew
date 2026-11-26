import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/games_repository.dart';
import '../../../domain/puzzles/ice_slide.dart' show Dir;
import '../../../domain/puzzles/progress.dart';
import '../../../domain/puzzles/twin_walkers.dart';
import '../../core/theme.dart';
import 'puzzle_common.dart';

/// Twin Walkers: one swipe moves both orbs; the lower one mirrors. Use walls to hold one back.
/// Endless levels from domain/puzzles/twin_walkers.dart; stars per level saved in GamesRepository.
class TwinWalkersScreen extends StatefulWidget {
  const TwinWalkersScreen({super.key});

  @override
  State<TwinWalkersScreen> createState() => _TwinWalkersScreenState();
}

class _TwinWalkersScreenState extends State<TwinWalkersScreen> with EndlessPuzzle<TwinWalkersScreen> {
  TwinLevel? _lv;

  int _top = 0;
  int _bottom = 0;
  int _moves = 0;
  final _history = <(int, int)>[];
  bool _usedHint = false;
  Dir? _hint;
  bool _stuck = false;
  bool _won = false;
  int _wonStars = 0;

  /// Orbs that were just held back (they squash for a moment).
  bool _bumpTop = false;
  bool _bumpBottom = false;
  Timer? _unbump;

  Offset _drag = Offset.zero;

  @override
  String get starsKey => GamesRepository.twinStars;

  @override
  String get gameTitle => 'Twin Walkers';

  @override
  List<(IconData, String)> get howTo => const [
        (Icons.swipe_rounded, 'Swipe (or use the arrows). Both orbs move one step at the same time.'),
        (Icons.swap_horiz_rounded, 'The lower orb is a mirror: when the top one goes left, it goes right. Up and down stay the same.'),
        (Icons.adjust_rounded, 'Get both orbs onto their rings at the same time.'),
        (Icons.crop_square_rounded, 'A wall or the edge holds an orb back while the other one still moves. That\'s how you line them up.'),
        (Icons.circle, 'Pits: if either orb would step into one, neither moves. (From level ${TwinIntro.pits}.)'),
        (Icons.screen_rotation_rounded, 'Some lower boards are upside down: then every way flips. (From level ${TwinIntro.upsideDown}.)'),
        (Icons.star_rounded, '3 stars at par (the fewest moves possible). A hint caps it at 2.'),
      ];

  @override
  void dispose() {
    _unbump?.cancel();
    super.dispose();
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
      _lv = lv;
      _usedHint = false; // a new level starts with full stars possible
      _reset(lv);
    });
  }

  void _reset(TwinLevel lv) {
    _top = lv.topStart;
    _bottom = lv.bottomStart;
    _moves = 0;
    _history.clear();
    _hint = null;
    _stuck = false;
    _won = false;
    _bumpTop = false;
    _bumpBottom = false;
  }

  void _bump({required bool top, required bool bottom}) {
    _unbump?.cancel();
    setState(() {
      _bumpTop = top;
      _bumpBottom = bottom;
    });
    _unbump = Timer(const Duration(milliseconds: 150), () {
      if (mounted) setState(() => _bumpTop = _bumpBottom = false);
    });
  }

  void _move(Dir d) {
    final lv = _lv;
    if (lv == null || _won) return;
    final m = lv.boards.move(_top, _bottom, d);
    if (m.pit || (m.top == _top && m.bottom == _bottom)) {
      // A pit, or both held back: nothing moves.
      HapticFeedback.selectionClick();
      _bump(top: true, bottom: true);
      return;
    }
    final heldTop = m.top == _top;
    final heldBottom = m.bottom == _bottom;
    if (heldTop || heldBottom) {
      HapticFeedback.lightImpact();
      _bump(top: heldTop, bottom: heldBottom);
    }
    setState(() {
      _history.add((_top, _bottom));
      _top = m.top;
      _bottom = m.bottom;
      _moves++;
      _hint = null;
    });
    if (lv.boards.solved(_top, _bottom)) {
      _win(lv);
    } else {
      setState(() => _stuck = lv.boards.solve(_top, _bottom) == null);
    }
  }

  Future<void> _win(TwinLevel lv) async {
    HapticFeedback.mediumImpact();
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
  }

  void _restart() {
    final lv = _lv;
    if (lv == null) return;
    setState(() => _reset(lv));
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
      return const PuzzleTip(text: 'Both orbs move together; the lower one mirrors left and right. Walls hold one back.', icon: Icons.info_outline_rounded);
    }
    return switch (level) {
      TwinIntro.bigger => const PuzzleTip(text: 'Bigger boards from here.', icon: Icons.open_in_full_rounded),
      TwinIntro.pits => const PuzzleTip(text: 'New: pits. If either orb would step in, neither moves.', icon: Icons.warning_amber_rounded),
      TwinIntro.upsideDown => const PuzzleTip(text: 'New: the lower board is upside down. Every way flips.', icon: Icons.screen_rotation_rounded),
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
                    PuzzleStatus(level: level, best: progress.starsFor(level), moves: _moves, par: lv.par),
                    const SizedBox(height: 10),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      child: tip == null
                          ? const SizedBox(width: double.infinity)
                          : Padding(padding: const EdgeInsets.only(bottom: 10), child: tip),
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
                        child: _boards(lv, c),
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
                                ArrowPad(onMove: _move, hint: _hint, verb: 'Swipe'),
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

  /// Both boards, stacked, with the mirror rule between them.
  Widget _boards(TwinLevel lv, EwColors c) {
    const gap = 34.0;
    final b = lv.boards;
    final upsideDown = b.mirror == TwinMirror.upsideDown;
    return LayoutBuilder(
      builder: (context, box) {
        final cell = max(0.0, min(box.maxWidth / b.width, (box.maxHeight - gap) / (2 * b.height))).floorToDouble();
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _board(b, b.top, b.topRing, _top, cell, c, solid: true, bumped: _bumpTop),
            SizedBox(
              height: gap,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(upsideDown ? Icons.screen_rotation_rounded : Icons.swap_horiz_rounded, size: 16, color: c.muted),
                  const SizedBox(width: 6),
                  Text(
                    upsideDown ? 'Upside down: every way flips' : 'Mirror: left and right swap',
                    style: ewText(12.5, 560, color: c.muted),
                  ),
                ],
              ),
            ),
            _board(b, b.bottom, b.bottomRing, _bottom, cell, c, solid: false, bumped: _bumpBottom),
          ],
        );
      },
    );
  }

  /// One board. The upper orb is solid, the lower one an outline, each with a ring to match.
  Widget _board(TwinBoards b, List<TwinCell> cells, int ring, int pos, double cell, EwColors c,
      {required bool solid, required bool bumped}) {
    final accent = solid ? c.warn : c.shorts;
    Offset at(int i) => Offset((i % b.width) * cell, (i ~/ b.width) * cell);
    final ringAt = at(ring);
    final orbAt = at(pos);
    return Container(
      width: cell * b.width,
      height: cell * b.height,
      decoration: BoxDecoration(
        color: Color.lerp(c.surface, accent, 0.06),
        borderRadius: BorderRadius.circular(cell * 0.3),
        border: Border.all(color: accent.withValues(alpha: 0.22)),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = 0; i < cells.length; i++)
            if (cells[i] != TwinCell.floor)
              Positioned(
                left: at(i).dx,
                top: at(i).dy,
                width: cell,
                height: cell,
                child: Padding(
                  padding: EdgeInsets.all(cell * (cells[i] == TwinCell.pit ? 0.18 : 0.06)),
                  child: DecoratedBox(
                    decoration: cells[i] == TwinCell.pit
                        ? BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.black.withValues(alpha: 0.55),
                            border: Border.all(color: c.bad.withValues(alpha: 0.5), width: 2),
                          )
                        : BoxDecoration(
                            color: Color.lerp(c.surfaceHigh, c.muted, 0.35),
                            borderRadius: BorderRadius.circular(cell * 0.24),
                            border: Border(bottom: BorderSide(color: Colors.black.withValues(alpha: 0.25), width: cell * 0.08)),
                          ),
                  ),
                ),
              ),
          // The ring, under the orb.
          Positioned(
            left: ringAt.dx,
            top: ringAt.dy,
            width: cell,
            height: cell,
            child: Padding(
              padding: EdgeInsets.all(cell * 0.12),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: _won ? 0.35 : 0.1),
                  border: Border.all(color: accent.withValues(alpha: 0.8), width: max(2.0, cell * 0.07)),
                ),
              ),
            ),
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOutCubic,
            left: orbAt.dx,
            top: orbAt.dy,
            width: cell,
            height: cell,
            child: AnimatedScale(
              scale: bumped ? 0.78 : (_won ? 1.12 : 1),
              duration: Duration(milliseconds: bumped ? 70 : 200),
              curve: bumped ? Curves.easeOut : Curves.easeOutBack,
              child: Padding(
                padding: EdgeInsets.all(cell * 0.2),
                child: DecoratedBox(
                  decoration: solid
                      ? BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [c.warn, c.insta],
                          ),
                          boxShadow: [
                            BoxShadow(color: c.warn.withValues(alpha: 0.4), blurRadius: cell * 0.25, offset: Offset(0, cell * 0.06)),
                          ],
                        )
                      : BoxDecoration(
                          shape: BoxShape.circle,
                          color: c.shorts.withValues(alpha: 0.18),
                          border: Border.all(color: c.shorts, width: max(2.5, cell * 0.1)),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
