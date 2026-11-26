import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/games_repository.dart';
import '../../../domain/games.dart';
import '../../core/theme.dart';
import 'puzzle_common.dart';

/// 60 seconds of mental arithmetic per level. Type the answer on the keypad; a right answer
/// moves on by itself, a wrong one (once it has as many digits as the answer) clears with a
/// shake. Reach the level's target to pass (endless levels, see SprintLevels).
class MathSprintScreen extends StatefulWidget {
  const MathSprintScreen({super.key});

  @override
  State<MathSprintScreen> createState() => _MathSprintScreenState();
}

enum _Phase { ready, playing, done }

class _MathSprintScreenState extends State<MathSprintScreen> with EndlessPuzzle<MathSprintScreen> {
  SprintGenerator _gen = SprintGenerator(SprintLevels.random(1));
  final _clock = Stopwatch();
  Timer? _ticker;

  _Phase _phase = _Phase.ready;
  late SprintQuestion _q = _gen.next(0);
  String _typed = '';
  int _score = 0;
  int _wrong = 0;
  int _stars = 0;
  bool _flashWrong = false;

  int get _left => (SprintLevels.seconds - _clock.elapsed.inMilliseconds / 1000).ceil().clamp(0, SprintLevels.seconds);

  @override
  String get starsKey => GamesRepository.sprintStars;

  @override
  String get gameTitle => 'Math Sprint';

  @override
  List<(IconData, String)> get howTo => const [
        (Icons.dialpad_rounded, 'Type each answer on the keypad. A right answer moves on by itself; Skip if you are stuck.'),
        (Icons.timer_outlined, '${SprintLevels.seconds} seconds per level. Get the target number right to pass.'),
        (Icons.trending_up_rounded, 'Every level starts a little harder: × comes in, then ÷, then bigger numbers.'),
        (Icons.star_rounded, '4 more than the target for 2 stars, 8 more for 3.'),
      ];

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Future<void> loadLevel(int next) async {
    _ticker?.cancel();
    _clock.stop();
    setState(() {
      level = next;
      _phase = _Phase.ready;
    });
  }

  void _start() {
    // The same questions every time this level is played.
    _gen = SprintGenerator(SprintLevels.random(level));
    setState(() {
      _phase = _Phase.playing;
      _score = 0;
      _wrong = 0;
      _typed = '';
      _q = _gen.next(SprintLevels.start(level));
    });
    _clock
      ..reset()
      ..start();
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted) return;
      if (_left <= 0) {
        _finish();
      } else {
        setState(() {});
      }
    });
  }

  Future<void> _finish() async {
    _ticker?.cancel();
    _clock.stop();
    final stars = SprintLevels.stars(level, _score);
    HapticFeedback.mediumImpact();
    setState(() {
      _phase = _Phase.done;
      _stars = stars;
    });
    if (stars > 0) await saveStars(level, stars);
  }

  void _key(String k) {
    if (_phase != _Phase.playing) return;
    if (k == '⌫') {
      if (_typed.isNotEmpty) setState(() => _typed = _typed.substring(0, _typed.length - 1));
      return;
    }
    if (k == 'skip') {
      setState(() {
        _typed = '';
        _q = _gen.next(SprintLevels.start(level) + _score);
      });
      return;
    }
    if (_typed.length >= 5) return;
    final typed = _typed + k;
    final answer = '${_q.answer}';
    if (typed == answer) {
      HapticFeedback.selectionClick();
      setState(() {
        _score++;
        _typed = '';
        _q = _gen.next(SprintLevels.start(level) + _score);
      });
    } else if (typed.length >= answer.length) {
      HapticFeedback.heavyImpact();
      setState(() {
        _wrong++;
        _typed = '';
        _flashWrong = true;
      });
      Future.delayed(const Duration(milliseconds: 260), () {
        if (mounted) setState(() => _flashWrong = false);
      });
    } else {
      setState(() => _typed = typed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Scaffold(
      appBar: puzzleAppBar(),
      body: SafeArea(
        top: false,
        child: switch (_phase) {
          _Phase.ready => _Intro(level: level, best: progress.starsFor(level), onStart: _start),
          _Phase.done => _Result(
              level: level,
              score: _score,
              wrong: _wrong,
              stars: _stars,
              onAgain: _start,
              onNext: () => loadLevel(level + 1),
            ),
          _Phase.playing => Column(
              children: [
                // Time bar.
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Row(
                    children: [
                      Text('$_left s', style: ewText(16, 700, color: _left <= 10 ? c.bad : c.text)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: _left / SprintLevels.seconds,
                            minHeight: 6,
                            backgroundColor: c.surfaceHigh,
                            color: _left <= 10 ? c.bad : c.warn,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text('$_score', style: ewText(20, 780, width: 82, color: c.good)),
                    ],
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_q.text, style: ewText(44, 760, width: 82, color: c.text)),
                        const SizedBox(height: 16),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 120),
                          constraints: const BoxConstraints(minWidth: 140),
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                          decoration: BoxDecoration(
                            color: _flashWrong ? c.bad.withValues(alpha: 0.18) : c.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: _flashWrong ? c.bad : c.surfaceHigh, width: 1.5),
                          ),
                          child: Text(
                            _typed.isEmpty ? '?' : _typed,
                            textAlign: TextAlign.center,
                            style: ewText(34, 760, width: 82, color: _typed.isEmpty ? c.muted : c.text),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                _Keypad(onKey: _key),
              ],
            ),
        },
      ),
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({required this.onKey});

  final ValueChanged<String> onKey;

  static const _rows = [
    ['1', '2', '3'],
    ['4', '5', '6'],
    ['7', '8', '9'],
    ['skip', '0', '⌫'],
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        children: [
          for (final row in _rows)
            Row(
              children: [
                for (final k in row)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Material(
                        color: k.length == 1 ? c.surface : c.surfaceHigh,
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => onKey(k),
                          child: SizedBox(
                            height: 58,
                            child: Center(
                              child: switch (k) {
                                '⌫' => Icon(Icons.backspace_outlined, color: c.text),
                                'skip' => Text('Skip', style: context.type.labelLarge?.copyWith(color: c.muted)),
                                _ => Text(k, style: ewText(24, 700, color: c.text)),
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro({required this.level, required this.best, required this.onStart});

  final int level;
  final int best;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final t = SprintLevels.target(level);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          Icon(Icons.bolt_rounded, size: 64, color: c.warn),
          const SizedBox(height: 16),
          Text('Level $level', textAlign: TextAlign.center, style: context.type.headlineSmall),
          const SizedBox(height: 6),
          Center(child: StarRow(stars: best, size: 20)),
          const SizedBox(height: 12),
          Text(
            'Get $t right in ${SprintLevels.seconds} seconds to pass. '
            '${t + 4} for 2 stars, ${t + 8} for 3.',
            textAlign: TextAlign.center,
            style: context.type.bodyMedium?.copyWith(color: c.muted),
          ),
          const Spacer(),
          FilledButton(onPressed: onStart, child: const Text('Start')),
        ],
      ),
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({
    required this.level,
    required this.score,
    required this.wrong,
    required this.stars,
    required this.onAgain,
    required this.onNext,
  });

  final int level;
  final int score;
  final int wrong;
  final int stars;
  final VoidCallback onAgain;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final t = SprintLevels.target(level);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          Text('$score', textAlign: TextAlign.center, style: ewText(88, 800, width: 75, color: stars > 0 ? c.good : c.warn, height: 1)),
          Text('correct in ${SprintLevels.seconds} s', textAlign: TextAlign.center, style: context.type.titleMedium),
          const SizedBox(height: 8),
          Text('$wrong wrong', textAlign: TextAlign.center, style: context.type.bodyMedium?.copyWith(color: c.muted)),
          const Spacer(),
          if (stars > 0)
            WinCard(
              stars: stars,
              text: (
                title: 'Level $level passed',
                line: stars == 3 ? 'Lightning fast.' : 'Get ${stars == 1 ? t + 4 : t + 8} for ${stars + 1} stars.',
              ),
              onNext: onNext,
              onReplay: onAgain,
            )
          else ...[
            Text('You need $t to pass. Go again.', textAlign: TextAlign.center, style: ewText(15, 600, color: c.warn)),
            const SizedBox(height: 12),
            FilledButton(onPressed: onAgain, child: const Text('Try again')),
          ],
        ],
      ),
    );
  }
}
