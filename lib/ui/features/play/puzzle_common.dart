import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../data/games_repository.dart';
import '../../../domain/puzzles/ice_slide.dart' show Dir;
import '../../../domain/puzzles/progress.dart';
import '../../../data/settings_keys.dart';
import '../../app_controller.dart';
import '../../core/theme.dart';
import 'win_stars.dart';

/// Shared pieces of the endless puzzle screens (Ice Slide, Jugs, Towers, Make the Number,
/// Twin Walkers):
/// saved stars and level switching ([EndlessPuzzle]), the status line, tips, the
/// Undo / Restart / Hint bar, the win card, the level picker, the how-to-play sheet and the
/// arrow pad.

/// Plays a game sound (names in GameSounds.kt) unless they're off. [rate]: speed and pitch.
void gameSound(BuildContext context, String name, {double rate = 1}) {
  final app = context.read<AppController>();
  if (app.settings.gameSounds) app.bridge.playSound(name, rate);
}

/// Saved stars, the current level, the level picker and the app bar for one endless puzzle.
/// The screen supplies [starsKey], [gameTitle], [howTo] and [loadLevel]; it calls [saveStars]
/// when a level is solved.
mixin EndlessPuzzle<W extends StatefulWidget> on State<W> {
  LevelProgress progress = LevelProgress.parse('');
  int level = 1;

  /// GamesRepository key holding this game's stars.
  String get starsKey;
  String get gameTitle;
  List<(IconData, String)> get howTo;

  /// Show level [next] (generate it, reset the board). Must set [level] first.
  Future<void> loadLevel(int next);

  @override
  void initState() {
    super.initState();
    context.read<AppController>().bridge.loadSounds();
    _openSaved();
  }

  /// Start where you left off: one past the highest solved level.
  Future<void> _openSaved() async {
    final raw = await context.read<GamesRepository>().getText(starsKey);
    if (!mounted) return;
    progress = LevelProgress.parse(raw);
    await loadLevel(progress.unlocked);
  }

  /// Keeps [stars] for [solved] if they beat the best so far.
  Future<void> saveStars(int solved, int stars) async {
    if (!progress.record(solved, stars)) return;
    await context.read<GamesRepository>().setText(starsKey, progress.encode());
    if (mounted) setState(() {});
  }

  Future<void> _pickLevel() async {
    final chosen = await showLevelPicker(context, title: '$gameTitle levels', progress: progress, current: level);
    if (chosen != null && mounted) loadLevel(chosen);
  }

  /// [clear]: over a drawn scene. Call from build (it follows the sound switch).
  PreferredSizeWidget puzzleAppBar({bool clear = false}) {
    final sounds = context.select<AppController, bool>((a) => a.settings.gameSounds);
    return AppBar(
      backgroundColor: clear ? Colors.transparent : null,
      title: Text(gameTitle),
      actions: [
        IconButton(
          tooltip: sounds ? 'Turn game sounds off' : 'Turn game sounds on',
          onPressed: () => context.read<AppController>().remember({SettingsKeys.gameSounds: sounds ? '0' : '1'}),
          icon: Icon(sounds ? Icons.volume_up_rounded : Icons.volume_off_rounded),
        ),
        IconButton(
          tooltip: 'How to play',
          onPressed: () => showHowToPlay(context, title: 'How to play $gameTitle', lines: howTo),
          icon: const Icon(Icons.help_outline_rounded),
        ),
        IconButton(tooltip: 'Levels', onPressed: _pickLevel, icon: const Icon(Icons.grid_view_rounded)),
      ],
    );
  }
}

/// Win-card text for a game with a par (fewest possible moves).
({String title, String line}) parWinText({required int stars, required int moves, required int par, required bool usedHint}) => (
      title: 'Solved in $moves ${moves == 1 ? 'move' : 'moves'}',
      line: switch (stars) {
        3 => moves < par ? 'Under par. How?!' : 'Perfect: solved at par.',
        2 => usedHint && moves <= par ? 'Solved with a hint. Try it without for 3 stars.' : 'Close. Par is $par.',
        _ => 'Solved. Par is $par, can you get closer?',
      },
    );

/// Win-card text for a game scored by hints.
({String title, String line}) hintWinText(int hints) => (
      title: 'Solved!',
      line: switch (hints) {
        0 => 'No hints. Pure reasoning.',
        1 => 'One hint. Try it without for 3 stars.',
        _ => '$hints hints. Replay it without for more stars.',
      },
    );

class StarRow extends StatelessWidget {
  const StarRow({super.key, required this.stars, this.size = 18});

  final int stars;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: size * 0.06),
            child: Icon(
              i < stars ? Icons.star_rounded : Icons.star_outline_rounded,
              size: size,
              color: i < stars ? c.warn : c.muted.withValues(alpha: 0.5),
            ),
          ),
      ],
    );
  }
}

/// "Level 12 ★★☆      Moves 3 · Par 6" for games with a par, "... Hints 1" for the others.
class PuzzleStatus extends StatelessWidget {
  const PuzzleStatus({super.key, required this.level, required this.best, this.moves, this.par, this.hints});

  final int level;
  final int best;
  final int? moves;
  final int? par;
  final int? hints;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final label = ewText(13, 520, color: c.muted);
    final m = moves;
    final p = par;
    return Row(
      children: [
        Text('Level $level', style: ewText(20, 720, color: c.text)),
        const SizedBox(width: 8),
        StarRow(stars: best, size: 16),
        const SizedBox(width: 12),
        // Shrinks instead of overflowing with big system fonts or long level numbers.
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: _right(c, label, m, p),
            ),
          ),
        ),
      ],
    );
  }

  Widget _right(EwColors c, TextStyle label, int? m, int? p) {
    if (m != null && p != null) {
      return Text.rich(
        TextSpan(
          children: [
            TextSpan(text: 'Moves ', style: label),
            TextSpan(text: '$m', style: ewText(15, 720, color: m > p ? c.warn : c.text)),
            TextSpan(text: '  ·  Par ', style: label),
            TextSpan(text: '$p', style: ewText(15, 720, color: c.good)),
          ],
        ),
      );
    }
    final h = hints;
    if (h == null) return const SizedBox.shrink();
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: 'Hints ', style: label),
          TextSpan(text: '$h', style: ewText(15, 720, color: h == 0 ? c.good : c.warn)),
        ],
      ),
    );
  }
}

/// A short tip under the status line (rules for new players, a new tile, "stuck", a hint).
class PuzzleTip extends StatelessWidget {
  const PuzzleTip({super.key, required this.text, required this.icon, this.color});

  final String text;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final col = color ?? c.shorts;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Color.alphaBlend(col.withValues(alpha: 0.14), c.surface.withValues(alpha: 0.88)), // readable over a scene
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: col),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: ewText(13, 520, color: c.text, height: 1.3))),
        ],
      ),
    );
  }
}

class PuzzleControls extends StatelessWidget {
  const PuzzleControls({
    super.key,
    required this.onUndo,
    required this.onRestart,
    required this.onHint,
  });

  final VoidCallback? onUndo;
  final VoidCallback? onRestart;
  final VoidCallback? onHint;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: _ControlButton(icon: Icons.undo_rounded, label: 'Undo', onTap: onUndo)),
        const SizedBox(width: 10),
        Expanded(child: _ControlButton(icon: Icons.replay_rounded, label: 'Restart', onTap: onRestart)),
        const SizedBox(width: 10),
        Expanded(child: _ControlButton(icon: Icons.lightbulb_outline_rounded, label: 'Hint', onTap: onHint)),
      ],
    );
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final on = onTap != null;
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap!();
              },
        child: SizedBox(
          height: 48,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 19, color: on ? c.text : c.muted.withValues(alpha: 0.5)),
              const SizedBox(width: 6),
              Text(label, style: ewText(14, 600, color: on ? c.text : c.muted.withValues(alpha: 0.5))),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown in place of the controls once a level is solved. Text from [parWinText] or [hintWinText].
class WinCard extends StatelessWidget {
  const WinCard({
    super.key,
    required this.stars,
    required this.text,
    required this.onNext,
    required this.onReplay,
  });

  final int stars;
  final ({String title, String line}) text;
  final VoidCallback onNext;
  final VoidCallback onReplay;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, (1 - t) * 24), child: child),
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: c.good.withValues(alpha: 0.45), width: 1.5),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            WinStars(stars: stars, onLand: (i) => gameSound(context, 'star', rate: const [1.0, 1.122, 1.26][i])),
            const SizedBox(height: 4),
            Text(text.title, style: ewText(18, 720, color: c.text)),
            const SizedBox(height: 2),
            Text(text.line, textAlign: TextAlign.center, style: ewText(13, 480, color: c.muted)),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: OutlinedButton(onPressed: onReplay, child: const Text('Replay'))),
                const SizedBox(width: 10),
                Expanded(child: FilledButton(onPressed: onNext, child: const Text('Next level'))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Grid of every unlocked level with its stars. Returns the chosen level.
Future<int?> showLevelPicker(BuildContext context, {required String title, required LevelProgress progress, required int current}) {
  final c = context.ew;
  final unlocked = progress.unlocked;
  return showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: c.bg,
    builder: (context) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text(title, style: ewText(20, 720, color: c.text)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(
                '${progress.solvedCount} solved · ${progress.totalStars} stars. Replay any level for more stars.',
                style: ewText(13, 480, color: c.muted),
              ),
            ),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 72,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                ),
                // Newest first: the level you're on is at the top.
                itemCount: unlocked,
                itemBuilder: (context, i) {
                  final level = unlocked - i;
                  final s = progress.starsFor(level);
                  final isCurrent = level == current;
                  return Material(
                    color: isCurrent ? c.good.withValues(alpha: 0.18) : c.surface,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => Navigator.of(context).pop(level),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('$level', style: ewText(18, 720, color: isCurrent ? c.good : c.text)),
                          const SizedBox(height: 2),
                          if (s > 0)
                            StarRow(stars: s, size: 11)
                          else
                            Text('new', style: ewText(10.5, 560, color: c.muted)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The rules, in a few short lines.
Future<void> showHowToPlay(BuildContext context, {required String title, required List<(IconData, String)> lines}) {
  final c = context.ew;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: c.bg,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: ewText(20, 720, color: c.text)),
            const SizedBox(height: 14),
            for (final (icon, text) in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, size: 20, color: c.shorts),
                    const SizedBox(width: 12),
                    Expanded(child: Text(text, style: ewText(14.5, 460, color: c.text, height: 1.35))),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Got it')),
            ),
          ],
        ),
      ),
    ),
  );
}

IconData arrowIcon(Dir d) => switch (d) {
      Dir.up => Icons.arrow_upward_rounded,
      Dir.down => Icons.arrow_downward_rounded,
      Dir.left => Icons.arrow_back_rounded,
      Dir.right => Icons.arrow_forward_rounded,
    };

/// Arrow buttons for anyone who prefers tapping to swiping. The hinted one glows.
class ArrowPad extends StatelessWidget {
  const ArrowPad({super.key, required this.onMove, required this.hint, this.verb = 'Slide'});

  final ValueChanged<Dir> onMove;
  final Dir? hint;

  /// Start of each button's spoken label ("Slide up").
  final String verb;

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
                child: Icon(arrowIcon(d), color: lit ? c.warn : c.text, semanticLabel: '$verb ${d.name}'),
              ),
            ),
          ),
        ),
      );
    }

    return Row(children: [b(Dir.left), b(Dir.up), b(Dir.down), b(Dir.right)]);
  }
}
