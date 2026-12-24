import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/games_repository.dart';
import '../../../domain/games.dart';
import '../../core/theme.dart';
import '../focus/scene_tools.dart';
import 'clock_scene.dart';
import 'game_scene.dart';
import 'puzzle_common.dart';

/// 60 seconds of mental arithmetic per level. Type the answer on the keypad; a right answer
/// moves on by itself, a wrong one (once it has as many digits as the answer) clears with a
/// shake. Reach the level's target to pass (endless levels, see SprintLevels). The picture is in
/// clock_scene.dart.
class MathSprintScreen extends StatefulWidget {
  const MathSprintScreen({super.key});

  @override
  State<MathSprintScreen> createState() => _MathSprintScreenState();
}

enum _Phase { ready, playing, done }

class _MathSprintScreenState extends State<MathSprintScreen> with EndlessPuzzle<MathSprintScreen>, GameLoop<MathSprintScreen> {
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

  final _stage = ClockStage();
  bool _drawn = false; // shaders loaded, or known not to run here
  ui.FragmentShader? _room;
  ui.FragmentShader? _gear;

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
  void initState() {
    super.initState();
    _loadShaders();
  }

  Future<void> _loadShaders() async {
    final room = await loadShader('shaders/clock_room.frag');
    final gear = await loadShader('shaders/gear.frag');
    if (!mounted) {
      room?.dispose();
      gear?.dispose();
      return;
    }
    setState(() {
      _drawn = true;
      _room = room;
      _gear = gear;
    });
  }

  @override
  bool step(double dt) => _stage.step(dt) || (_phase == _Phase.playing && !still);

  @override
  void dispose() {
    _ticker?.cancel();
    _room?.dispose();
    _gear?.dispose();
    super.dispose();
  }

  @override
  Future<void> loadLevel(int next) async {
    _ticker?.cancel();
    _clock.stop();
    _stage.reset();
    setState(() {
      level = next;
      _phase = _Phase.ready;
    });
    wake();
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
        if (still) frame.value++; // the fuse still burns, in steps
      }
    });
    _stage.reset();
    wake();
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
    _stage.finish(passed: stars > 0);
    gameSound(context, stars > 0 ? 'boom' : 'no');
    wake();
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
      gameSound(context, 'tick', rate: 1 + 0.02 * (_score % 12));
      _stage.answer(true);
      setState(() {
        _score++;
        _typed = '';
        _q = _gen.next(SprintLevels.start(level) + _score);
      });
      wake();
    } else if (typed.length >= answer.length) {
      HapticFeedback.heavyImpact();
      gameSound(context, 'no');
      _stage.answer(false);
      wake();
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
  Widget build(BuildContext context) => Scaffold(
        extendBodyBehindAppBar: true,
        appBar: puzzleAppBar(clear: true),
        body: _drawn
            ? SceneFit(minHeight: 640, builder: _scene)
            : const Center(child: CircularProgressIndicator()),
      );

  Widget _scene(Size size, EdgeInsets padding) {
    final c = context.ew;
    final l = ClockLayout(size: size, padding: padding);
    final playing = _phase == _Phase.playing;
    return Stack(
      children: [
        Positioned.fill(
          child: StillPicture(
            painter: ClockRoomPainter(layout: l, room: _room),
            id: l.radius,
            color: const Color(0xFF171015),
          ),
        ),
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: ClockPainter(
                stage: _stage,
                layout: l,
                gear: _gear,
                level: level,
                score: _phase == _Phase.ready ? null : _score,
                burnt: () => _phase == _Phase.playing ? _clock.elapsedMilliseconds / (SprintLevels.seconds * 1000) : null,
                time: () => time,
                repaint: frame,
              ),
            ),
          ),
        ),
        Positioned(
          left: 18,
          right: 18,
          top: padding.top + 4,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  playing ? '$_score of ${SprintLevels.target(level)}' : 'Level $level',
                  style: skyText(20, 740, width: 88),
                ),
              ),
              if (playing)
                Text('$_left s', style: skyText(20, 740, width: 88).copyWith(color: _left <= 10 ? c.bad : c.text))
              else
                StarRow(stars: progress.starsFor(level)),
            ],
          ),
        ),
        // On the glass: the question, or what this level asks, or how it went.
        Positioned.fromRect(
          rect: Rect.fromCenter(center: l.dial, width: l.radius * 1.42, height: l.radius * 1.04),
          child: AnimatedBuilder(
            animation: frame,
            builder: (context, child) => Transform.translate(offset: Offset(_stage.shake, 0), child: child),
            child: FittedBox(fit: BoxFit.scaleDown, child: _dial(l)),
          ),
        ),
        if (playing)
          Positioned(
            left: 16,
            right: 16,
            top: l.keys,
            child: _Keypad(onKey: _key, height: l.keyHeight),
          )
        else
          Positioned(left: 16, right: 16, bottom: padding.bottom + 12, child: _below(c)),
      ],
    );
  }

  static const _ink = Color(0xFF331A08);

  Widget _dial(ClockLayout l) {
    final t = SprintLevels.target(level);
    switch (_phase) {
      case _Phase.ready:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('$t', style: ewText(68, 800, width: 78, color: _ink, height: 1)),
            Text('right in ${SprintLevels.seconds} seconds', style: ewText(15.5, 660, color: _ink)),
            const SizedBox(height: 4),
            Text('${t + 4} for 2 stars, ${t + 8} for 3', style: ewText(13.5, 560, color: _ink)),
          ],
        );
      case _Phase.done:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('$_score', style: ewText(76, 800, width: 76, color: _ink, height: 1)),
            Text('correct in ${SprintLevels.seconds} s', style: ewText(15.5, 660, color: _ink)),
            const SizedBox(height: 4),
            Text('$_wrong wrong', style: ewText(13.5, 560, color: _ink)),
          ],
        );
      case _Phase.playing:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_q.text, style: ewText(42, 790, width: 80, color: _ink, height: 1.1)),
            const SizedBox(height: 10),
            // The answer, in a counter window like the date on a watch.
            AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              constraints: const BoxConstraints(minWidth: 132),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF120A06), Color(0xFF38200F), Color(0xFF1A0E07)],
                  stops: [0, 0.55, 1],
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _flashWrong ? const Color(0xFFE03A2E) : const Color(0xFFB07A2C), width: 2.5),
              ),
              child: Text(
                _typed.isEmpty ? '?' : _typed,
                textAlign: TextAlign.center,
                style: ewText(34, 780, width: 82, color: Color(_typed.isEmpty ? 0xFFA07848 : 0xFFFFD890), height: 1.15),
              ),
            ),
          ],
        );
    }
  }

  /// Under the dial when nobody is typing.
  Widget _below(EwColors c) {
    if (_phase == _Phase.ready) {
      return SizedBox(
        width: double.infinity,
        child: FilledButton(onPressed: _start, child: const Text('Light the fuse')),
      );
    }
    final t = SprintLevels.target(level);
    if (_stars > 0) {
      return WinCard(
        stars: _stars,
        text: (
          title: 'Level $level passed',
          line: _stars == 3 ? 'Lightning fast.' : 'Get ${_stars == 1 ? t + 4 : t + 8} for ${_stars + 1} stars.',
        ),
        onNext: () => loadLevel(level + 1),
        onReplay: _start,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('You need $t to pass. Go again.', textAlign: TextAlign.center, style: skyText(15, 640)),
        const SizedBox(height: 12),
        FilledButton(onPressed: _start, child: const Text('Try again')),
      ],
    );
  }
}

/// Brass and ebony keys on the bench.
class _Keypad extends StatelessWidget {
  const _Keypad({required this.onKey, required this.height});

  final ValueChanged<String> onKey;
  final double height;

  static const _rows = [
    ['1', '2', '3'],
    ['4', '5', '6'],
    ['7', '8', '9'],
    ['skip', '0', '⌫'],
  ];

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (final (i, row) in _rows.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : ClockLayout.keyGap),
              child: Row(
                children: [
                  for (final (j, k) in row.indexed) ...[
                    if (j > 0) const SizedBox(width: ClockLayout.keyGap),
                    Expanded(child: _key(k)),
                  ],
                ],
              ),
            ),
        ],
      );

  Widget _key(String k) {
    const cream = Color(0xFFFFF0D2);
    final digit = k.length == 1 && k != '⌫';
    return Container(
      height: height,
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFDC94), Color(0xFF8A5520)],
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [BoxShadow(color: Color(0xA6000000), blurRadius: 5, offset: Offset(0, 4))],
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: digit ? const [Color(0xFF4A3B40), Color(0xFF1C1418)] : const [Color(0xFF6E4424), Color(0xFF38200F)],
          ),
          borderRadius: BorderRadius.circular(15.5),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(15.5),
            onTap: () => onKey(k),
            child: Center(
              child: switch (k) {
                '⌫' => const Icon(Icons.backspace_outlined, color: cream, semanticLabel: 'Delete'),
                'skip' => Text('Skip', style: ewText(16, 680, color: cream)),
                _ => Text(k, style: ewText(25, 740, color: cream, height: 1)),
              },
            ),
          ),
        ),
      ),
    );
  }
}
