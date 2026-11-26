import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/games_repository.dart';
import '../../../domain/puzzles/jugs.dart';
import '../../../domain/puzzles/progress.dart';
import '../../core/theme.dart';
import 'puzzle_common.dart';

/// Jugs: get exactly the target litres in any jug, with fill, empty and pour.
/// Tap a jug to pick it up, tap another to pour into it. Endless levels from
/// domain/puzzles/jugs.dart; stars per level saved in GamesRepository.
class JugsScreen extends StatefulWidget {
  const JugsScreen({super.key});

  @override
  State<JugsScreen> createState() => _JugsScreenState();
}

class _JugsScreenState extends State<JugsScreen> with EndlessPuzzle<JugsScreen> {
  JugsLevel? _lv;

  List<int> _state = const [];
  int _moves = 0;
  final _history = <List<int>>[];
  int? _selected;
  bool _usedHint = false;
  JugAction? _hint;
  bool _won = false;
  int _wonStars = 0;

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
      _lv = lv;
      _state = List.of(lv.start);
      _moves = 0;
      _history.clear();
      _selected = null;
      _usedHint = false;
      _hint = null;
      _won = false;
    });
  }

  void _act(JugAction a) {
    final lv = _lv;
    if (lv == null || _won) return;
    final next = lv.apply(_state, a);
    if (next == null) {
      HapticFeedback.selectionClick(); // nothing to do (full, empty, or nowhere to pour)
      setState(() => _selected = null);
      return;
    }
    HapticFeedback.lightImpact();
    setState(() {
      _history.add(_state);
      _state = next;
      _moves++;
      _selected = null;
      _hint = null;
    });
    if (lv.solved(next)) _win(lv);
  }

  Future<void> _win(JugsLevel lv) async {
    HapticFeedback.mediumImpact();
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
        return;
      }
      HapticFeedback.selectionClick();
      setState(() => _selected = i);
    } else if (sel == i) {
      setState(() => _selected = null);
    } else {
      _act(JugAction.pour(sel, i));
    }
  }

  void _undo() {
    if (_history.isEmpty || _won) return;
    setState(() {
      _state = _history.removeLast();
      _moves = max(0, _moves - 1);
      _selected = null;
      _hint = null;
    });
  }

  void _restart() {
    final lv = _lv;
    if (lv == null) return;
    setState(() {
      _state = List.of(lv.start);
      _moves = 0;
      _history.clear();
      _selected = null;
      _hint = null;
      _won = false;
    });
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
      _selected = null;
    });
  }

  String _jugName(int i) => '${_lv!.caps[i]} L';

  String _hintText(JugAction a) => switch (a.kind) {
        JugKind.fill => 'Fill the ${_jugName(a.from)} jug.',
        JugKind.empty => 'Empty the ${_jugName(a.from)} jug.',
        JugKind.pour => 'Pour the ${_jugName(a.from)} jug into the ${_jugName(a.to)} jug.',
      };

  Widget? _tip(EwColors c) {
    final lv = _lv!;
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
                    const SizedBox(height: 14),
                    _Target(target: lv.target, won: _won),
                    const SizedBox(height: 10),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      child: _tip(c) == null ? const SizedBox(width: double.infinity) : _tip(c),
                    ),
                    Expanded(child: _jugs(lv, c)),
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
                          : PuzzleControls(
                              key: const ValueKey('play'),
                              onUndo: _history.isEmpty ? null : _undo,
                              onRestart: _moves == 0 ? null : _restart,
                              onHint: _showHint,
                            ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _jugs(JugsLevel lv, EwColors c) {
    final maxCap = lv.caps.reduce(max);
    return LayoutBuilder(
      builder: (context, box) {
        final n = lv.caps.length;
        final jugWidth = min((box.maxWidth - 24.0 * (n - 1)) / n, 104.0);
        // Room for the label above and the buttons below.
        final buttons = lv.shareMode ? 0.0 : 52.0;
        final tallest = max(40.0, box.maxHeight - 64 - buttons);
        // Shrinks as a whole on small screens or large text instead of overflowing.
        return FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < n; i++) ...[
              if (i > 0) const SizedBox(width: 24),
              SizedBox(
                width: max(jugWidth, 88.0), // room for the Fill and Empty buttons
                child: _Jug(
                  cap: lv.caps[i],
                  amount: _state[i],
                  height: max(70.0, tallest * lv.caps[i] / maxCap),
                  selected: _selected == i,
                  target: _state[i] == lv.target,
                  hintFrom: _hint != null && _hint!.from == i,
                  hintTo: _hint != null && _hint!.kind == JugKind.pour && _hint!.to == i,
                  pourable: _selected != null && _selected != i,
                  onTap: () => _tapJug(i),
                  onFill: lv.shareMode || _won ? null : () => _act(JugAction.fill(i)),
                  onEmpty: lv.shareMode || _won ? null : () => _act(JugAction.empty(i)),
                  showButtons: !lv.shareMode,
                ),
              ),
            ],
          ],
          ),
        );
      },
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
        color: col.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(40),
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

class _Jug extends StatelessWidget {
  const _Jug({
    required this.cap,
    required this.amount,
    required this.height,
    required this.selected,
    required this.target,
    required this.hintFrom,
    required this.hintTo,
    required this.pourable,
    required this.onTap,
    required this.onFill,
    required this.onEmpty,
    required this.showButtons,
  });

  final int cap;
  final int amount;
  final double height;
  final bool selected;
  final bool target;
  final bool hintFrom;
  final bool hintTo;
  final bool pourable;
  final VoidCallback onTap;
  final VoidCallback? onFill;
  final VoidCallback? onEmpty;
  final bool showButtons;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final border = target
        ? c.good
        : selected
            ? c.warn
            : (hintFrom || hintTo)
                ? c.warn.withValues(alpha: 0.7)
                : pourable
                    ? c.shorts.withValues(alpha: 0.7)
                    : c.muted.withValues(alpha: 0.45);
    final water = target ? c.good : c.shorts;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$amount', style: ewText(22, 780, color: target ? c.good : c.text, height: 1)),
        Text('of $cap L', style: ewText(12, 540, color: c.muted)),
        const SizedBox(height: 8),
        Semantics(
          button: true,
          label: '$cap litre jug with $amount litres',
          child: GestureDetector(
            onTap: onTap,
            child: AnimatedSlide(
              offset: selected ? const Offset(0, -0.06) : Offset.zero,
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutBack,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: height,
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(10), bottom: Radius.circular(22)),
                  border: Border.all(color: border, width: selected || target ? 3 : 2),
                  boxShadow: selected
                      ? [BoxShadow(color: c.warn.withValues(alpha: 0.25), blurRadius: 16, offset: const Offset(0, 8))]
                      : null,
                ),
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(8), bottom: Radius.circular(20)),
                  child: Stack(
                    children: [
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 420),
                          curve: Curves.easeOutCubic,
                          height: height * amount / cap,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [water.withValues(alpha: 0.65), water.withValues(alpha: 0.95)],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (showButtons) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _SmallButton(icon: Icons.water_drop_rounded, tooltip: 'Fill $cap L jug', onTap: amount < cap ? onFill : null),
              const SizedBox(width: 6),
              _SmallButton(icon: Icons.delete_outline_rounded, tooltip: 'Empty $cap L jug', onTap: amount > 0 ? onEmpty : null),
            ],
          ),
        ],
      ],
    );
  }
}

class _SmallButton extends StatelessWidget {
  const _SmallButton({required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: onTap == null ? c.surface : c.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 36,
            child: Icon(icon, size: 19, color: onTap == null ? c.muted.withValues(alpha: 0.4) : c.text),
          ),
        ),
      ),
    );
  }
}
