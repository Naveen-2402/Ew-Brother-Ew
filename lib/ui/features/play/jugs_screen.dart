import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/games_repository.dart';
import '../../../domain/puzzles/jugs.dart';
import '../../../domain/puzzles/progress.dart';
import '../../core/theme.dart';
import '../focus/scene_tools.dart';
import 'game_scene.dart';
import 'jugs_scene.dart';
import 'puzzle_common.dart';

/// Jugs: get exactly the target litres in any jug, with fill, empty and pour.
/// Tap a jug to pick it up, tap another to pour into it. Endless levels from
/// domain/puzzles/jugs.dart; stars per level saved in GamesRepository; drawn by jugs_scene.dart.
class JugsScreen extends StatefulWidget {
  const JugsScreen({super.key});

  @override
  State<JugsScreen> createState() => _JugsScreenState();
}

class _JugsScreenState extends State<JugsScreen> with EndlessPuzzle<JugsScreen>, GameLoop<JugsScreen> {
  JugsLevel? _lv;

  /// The last level loaded: its jugs stay on screen while the next one is made.
  JugsLevel? _drawn;
  JugsStage? _stage;
  bool _ready = false; // shaders loaded, or known not to run here
  ui.FragmentShader? _room;
  var _glass = <ui.FragmentShader>[];

  List<int> _state = const [];
  int _moves = 0;
  final _history = <List<int>>[];
  int? _selected;
  bool _usedHint = false;
  JugAction? _hint;
  bool _won = false;

  /// The winning pour has landed: show the card.
  bool _landed = false;
  int _wonStars = 0;

  @override
  void initState() {
    super.initState();
    _loadShaders();
  }

  Future<void> _loadShaders() async {
    final room = await loadShader('shaders/potion_shop.frag');
    final glass = [for (var i = 0; i < 3; i++) await loadShader('shaders/potion.frag')];
    if (!mounted) {
      for (final s in [room, ...glass]) {
        s?.dispose();
      }
      return;
    }
    setState(() {
      _ready = true;
      _room = room;
      _glass = [...glass.nonNulls];
    });
  }

  @override
  void dispose() {
    _room?.dispose();
    for (final s in _glass) {
      s.dispose();
    }
    super.dispose();
  }

  @override
  bool step(double dt) => _stage?.step(dt) ?? false;

  @override
  String get starsKey => GamesRepository.jugsStars;

  @override
  String get gameTitle => 'Jugs';

  @override
  List<(IconData, String)> get howTo => const [
        (Icons.flag_rounded, 'Get exactly the target amount in any one jug.'),
        (Icons.touch_app_rounded, 'Tap a jug to pick it up, then tap another jug to pour into it.'),
        (Icons.water_drop_rounded, 'Fill fills a jug to the top from the tap. Empty pours it all away.'),
        (Icons.straighten_rounded, 'No pouring "about half": a pour always stops when one jug is empty or the other is full.'),
        (Icons.swap_horiz_rounded, 'Share levels (from level 20): no tap and no sink. Only pouring between jugs.'),
        (Icons.star_rounded, '3 stars at par (the fewest moves possible). A hint caps it at 2.'),
      ];

  @override
  Future<void> loadLevel(int next) async {
    setState(() {
      _lv = null;
      level = next;
    });
    final lv = await compute(JugsGenerator.generate, next);
    if (!mounted || next != level) return;
    setState(() {
      _lv = _drawn = lv;
      _stage = JugsStage(lv.caps, lv.start);
      _state = List.of(lv.start);
      _moves = 0;
      _history.clear();
      _selected = null;
      _usedHint = false;
      _hint = null;
      _won = _landed = false;
    });
    wake();
  }

  void _pick(int? jug) {
    setState(() => _selected = _stage?.selected = jug);
    wake();
  }

  void _act(JugAction a) {
    final lv = _lv;
    if (lv == null || _won) return;
    final next = lv.apply(_state, a);
    if (next == null) {
      HapticFeedback.selectionClick(); // nothing to do (full, empty, or nowhere to pour)
      gameSound(context, 'no');
      _pick(null);
      return;
    }
    HapticFeedback.lightImpact();
    final before = _state;
    setState(() {
      _history.add(_state);
      _state = next;
      _moves++;
      _selected = _stage!.selected = null;
      _hint = null;
    });
    final solved = lv.solved(next);
    _stage!.play(
      a,
      before,
      next,
      onFlow: (seconds) => gameSound(context, 'pour', rate: 0.95 / seconds),
      onDone: solved ? () => _land(next.indexOf(lv.target)) : null,
    );
    if (solved) _win(lv);
    wake();
  }

  /// The pour that solved it has been drawn to its end.
  void _land(int jug) {
    if (!mounted || _lv == null) return; // left, or already on the way to another level
    HapticFeedback.mediumImpact();
    gameSound(context, 'win');
    _stage!.celebrate(jug);
    setState(() => _landed = true);
  }

  Future<void> _win(JugsLevel lv) async {
    final stars = parStars(_moves, lv.par, usedHint: _usedHint);
    setState(() {
      _won = true;
      _wonStars = stars;
    });
    await saveStars(lv.level, stars);
  }

  void _tapJug(int i) {
    final lv = _lv;
    if (lv == null || _won) return;
    final sel = _selected;
    if (sel == null) {
      if (_state[i] == 0) {
        HapticFeedback.selectionClick(); // nothing in it to pour
        gameSound(context, 'no');
        return;
      }
      HapticFeedback.selectionClick();
      gameSound(context, 'glass', rate: 1.25 - 0.4 * _state[i] / lv.caps[i]);
      _pick(i);
    } else if (sel == i) {
      _pick(null);
    } else {
      _act(JugAction.pour(sel, i));
    }
  }

  void _undo() {
    if (_history.isEmpty || _won) return;
    setState(() {
      _state = _history.removeLast();
      _moves = max(0, _moves - 1);
      _selected = _stage!.selected = null;
      _hint = null;
    });
    _stage!.settle(_state);
    wake();
  }

  void _restart() {
    final lv = _lv;
    if (lv == null) return;
    setState(() {
      _state = List.of(lv.start);
      _moves = 0;
      _history.clear();
      _selected = _stage!.selected = null;
      _hint = null;
      _won = _landed = false;
    });
    _stage!.settle(_state);
    wake();
  }

  void _restartAfterWin() {
    setState(() => _usedHint = false);
    _restart();
  }

  void _showHint() {
    final lv = _lv;
    if (lv == null || _won) return;
    final sol = lv.solve(_state);
    if (sol == null || sol.isEmpty) return; // every state here can still reach the target
    setState(() {
      _hint = sol.first;
      _usedHint = true;
      _selected = _stage!.selected = null;
    });
    wake();
  }

  String _jugName(int i) => '${_drawn!.caps[i]} L';

  String _hintText(JugAction a) => switch (a.kind) {
        JugKind.fill => 'Fill the ${_jugName(a.from)} jug.',
        JugKind.empty => 'Empty the ${_jugName(a.from)} jug.',
        JugKind.pour => 'Pour the ${_jugName(a.from)} jug into the ${_jugName(a.to)} jug.',
      };

  Widget? _tip(EwColors c) {
    final lv = _drawn!;
    if (_hint != null) return PuzzleTip(text: _hintText(_hint!), icon: Icons.lightbulb_rounded, color: c.warn);
    if (_selected != null) {
      return PuzzleTip(text: 'Now tap the jug to pour into. Tap the ${_jugName(_selected!)} jug again to put it down.', icon: Icons.touch_app_rounded);
    }
    if (_moves > 0) return null;
    if (lv.shareMode) {
      return const PuzzleTip(text: 'Share level: no tap, no sink. Only pour between jugs.', icon: Icons.swap_horiz_rounded);
    }
    if (level <= 2) {
      return const PuzzleTip(text: 'Fill, empty, or tap one jug then another to pour.', icon: Icons.info_outline_rounded);
    }
    if (level == 15) return const PuzzleTip(text: 'New: a third jug.', icon: Icons.add_circle_outline_rounded);
    return null;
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

  Widget _scene(JugsLevel lv, Size size, EdgeInsets padding) {
    final c = context.ew;
    final l = JugsLayout(size: size, padding: padding, caps: lv.caps, share: lv.shareMode);
    return Stack(
      children: [
        Positioned.fill(
          child: StillPicture(
            painter: PotionShopPainter(l, _room),
            // Another number of jugs or a share level moves the taps.
            id: (l.counter, l.pipe, l.xs.length),
            color: const Color(0xFF1C1524),
          ),
        ),
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: JugsPainter(
                stage: _stage!,
                layout: l,
                color: potionColor(lv.level),
                shaders: _glass,
                hint: _hint,
                time: () => time,
                repaint: frame,
              ),
            ),
          ),
        ),
        for (var i = 0; i < lv.caps.length; i++) ...[
          Positioned(
            left: l.xs[i] - l.pitch / 2,
            top: l.seat - l.heights[i] - 24,
            width: l.pitch,
            height: l.heights[i] + 24 + 20 * l.unit,
            child: Semantics(
              button: true,
              label: '${lv.caps[i]} litre jug with ${_state[i]} litres',
              child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _tapJug(i)),
            ),
          ),
          Positioned(
            left: l.xs[i] - l.plate / 2,
            top: l.front + 8,
            width: l.plate,
            child: Column(
              children: [
                _Label(amount: _state[i], cap: lv.caps[i], solved: _landed && _state[i] == lv.target),
                if (!lv.shareMode) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _JugButton(
                          text: 'Fill',
                          label: 'Fill the ${lv.caps[i]} litre jug',
                          onTap: _won || _state[i] == lv.caps[i] ? null : () => _act(JugAction.fill(i)),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _JugButton(
                          text: 'Empty',
                          label: 'Empty the ${lv.caps[i]} litre jug',
                          onTap: _won || _state[i] == 0 ? null : () => _act(JugAction.empty(i)),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
        Positioned(
          left: 16,
          right: 16,
          top: padding.top + 4,
          child: Column(
            children: [
              PuzzleStatus(level: level, best: progress.starsFor(level), moves: _moves, par: lv.par),
              const SizedBox(height: 10),
              _Target(target: lv.target, won: _landed),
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
            child: _landed
                ? WinCard(
                    key: const ValueKey('won'),
                    stars: _wonStars,
                    text: parWinText(stars: _wonStars, moves: _moves, par: lv.par, usedHint: _usedHint),
                    onNext: () {
                      if (_lv != null) loadLevel(level + 1); // not twice while it loads
                    },
                    onReplay: _restartAfterWin,
                  )
                : PuzzleControls(
                    key: const ValueKey('play'),
                    onUndo: _history.isEmpty || _won ? null : _undo,
                    onRestart: _moves == 0 || _won ? null : _restart,
                    onHint: _won ? null : _showHint,
                  ),
          ),
        ),
      ],
    );
  }
}

class _Target extends StatelessWidget {
  const _Target({required this.target, required this.won});

  final int target;
  final bool won;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final col = won ? c.good : c.shorts;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xCC171020),
        borderRadius: BorderRadius.circular(40),
        border: Border.all(color: col.withValues(alpha: 0.55), width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(won ? Icons.check_circle_rounded : Icons.flag_rounded, size: 20, color: col),
          const SizedBox(width: 8),
          Text('Get exactly ', style: ewText(15, 520, color: c.text)),
          Text('$target L', style: ewText(20, 780, color: col)),
          Text(' in a jug', style: ewText(15, 520, color: c.text)),
        ],
      ),
    );
  }
}

/// The plate on the counter under a jug: what is in it, of how much.
class _Label extends StatelessWidget {
  const _Label({required this.amount, required this.cap, required this.solved});

  final int amount;
  final int cap;
  final bool solved;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Container(
      height: 38,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xE6140D1B),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: solved ? c.good : const Color(0x99C98A4B), width: 1.4),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: '$amount', style: ewText(23, 780, color: solved ? c.good : c.text)),
              TextSpan(text: '  of $cap L', style: ewText(13, 540, color: c.muted)),
            ],
          ),
        ),
      ),
    );
  }
}

class _JugButton extends StatelessWidget {
  const _JugButton({required this.text, required this.label, required this.onTap});

  final String text;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final on = onTap != null;
    return Semantics(
      button: true,
      enabled: on,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: on ? const Color(0xFF5B3423) : const Color(0x80241720),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(11),
          side: BorderSide(color: on ? const Color(0xFFC98A4B) : const Color(0x33C98A4B), width: 1.2),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: onTap,
          child: SizedBox(
            height: 42,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(text, style: ewText(14, 640, color: on ? c.text : c.muted.withValues(alpha: 0.5))),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
