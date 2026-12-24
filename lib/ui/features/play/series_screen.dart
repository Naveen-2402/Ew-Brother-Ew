import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/games_repository.dart';
import '../../../domain/games.dart';
import '../../core/theme.dart';
import '../focus/scene_tools.dart';
import 'game_scene.dart';
import 'puzzle_common.dart';
import 'star_scene.dart';

/// Five number series per level, each level a little harder (endless, see SeriesLevels).
/// Pick what comes next; the rule is shown after. 3 right passes the level. The picture is in
/// star_scene.dart.
class SeriesScreen extends StatefulWidget {
  const SeriesScreen({super.key});

  @override
  State<SeriesScreen> createState() => _SeriesScreenState();
}

class _SeriesScreenState extends State<SeriesScreen> with EndlessPuzzle<SeriesScreen>, GameLoop<SeriesScreen> {
  SeriesGenerator _gen = SeriesGenerator(SeriesLevels.random(1));

  int _round = 0;
  int _score = 0;
  late SeriesPuzzle _p = _gen.next(0);
  int? _picked;
  bool _done = false;
  int _stars = 0;

  /// Right or wrong, for each series answered in this level.
  List<bool> _results = const [];

  final _stage = SkyStage();
  bool _drawn = false; // shader loaded, or known not to run here
  ui.FragmentShader? _sky;

  @override
  String get starsKey => GamesRepository.seriesStars;

  @override
  String get gameTitle => 'What comes next';

  @override
  List<(IconData, String)> get howTo => const [
        (Icons.timeline_rounded, 'Spot the pattern and pick the number that comes next.'),
        (Icons.format_list_numbered_rounded, '${SeriesLevels.rounds} series per level. Get 3 right to pass.'),
        (Icons.trending_up_rounded, 'New kinds of pattern come in, and the numbers keep growing.'),
        (Icons.star_rounded, '4 right for 2 stars, all ${SeriesLevels.rounds} for 3.'),
      ];

  @override
  void initState() {
    super.initState();
    _loadShader();
  }

  Future<void> _loadShader() async {
    final sky = await loadShader('shaders/observatory.frag');
    if (!mounted) {
      sky?.dispose();
      return;
    }
    setState(() {
      _drawn = true;
      _sky = sky;
    });
  }

  @override
  void dispose() {
    _sky?.dispose();
    super.dispose();
  }

  @override
  bool step(double dt) => _stage.step(dt);

  @override
  Future<void> loadLevel(int next) async {
    setState(() {
      level = next;
      // The same series every time this level is played.
      _gen = SeriesGenerator(SeriesLevels.random(next));
      _round = 0;
      _score = 0;
      _picked = null;
      _done = false;
      _results = const [];
      _p = _gen.next(SeriesLevels.start(next));
    });
    _stage.show();
    wake();
  }

  void _pick(int option) {
    if (_picked != null) return;
    final right = option == _p.answer;
    if (right) {
      HapticFeedback.selectionClick();
      gameSound(context, 'star', rate: 1 + 0.08 * _score);
    } else {
      HapticFeedback.heavyImpact();
      gameSound(context, 'no');
    }
    _stage.answer(right: right);
    setState(() {
      _picked = option;
      _results = [..._results, right];
      if (right) _score++;
    });
    wake();
  }

  Future<void> _next() async {
    if (_round + 1 >= SeriesLevels.rounds) {
      final stars = SeriesLevels.stars(_score);
      setState(() {
        _done = true;
        _stars = stars;
      });
      _stage.finish(passed: stars > 0);
      if (stars > 0) gameSound(context, 'win');
      wake();
      if (stars > 0) await saveStars(level, stars);
      return;
    }
    setState(() {
      _round++;
      _picked = null;
      _p = _gen.next(SeriesLevels.start(level) + _round);
    });
    _stage.show();
    wake();
  }

  Widget _option(int o) => _Lens(
        label: '$o',
        state: _picked == null
            ? _OptionState.idle
            : (o == _p.answer ? _OptionState.right : (o == _picked ? _OptionState.wrong : _OptionState.faded)),
        onTap: () => _pick(o),
      );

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
    final l = SkyLayout(size: size, padding: padding, seed: level * 5 + _round);
    final picked = _picked;
    return Stack(
      children: [
        Positioned.fill(
          child: StillPicture(
            painter: ObservatoryPainter(layout: l, level: level, sky: _sky),
            id: (level, l.floor),
            color: const Color(0xFF070914),
          ),
        ),
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: StarPainter(
                stage: _stage,
                layout: l,
                puzzle: _p,
                results: _results,
                round: _round,
                done: _done,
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
              Expanded(child: Text('Level $level', style: skyText(20, 740, width: 88))),
              if (_done)
                StarRow(stars: progress.starsFor(level))
              else
                Text('${_round + 1} of ${SeriesLevels.rounds}  ·  $_score right', style: skyText(14, 640)),
            ],
          ),
        ),
        // The numbers are painted: this is for screen readers.
        if (!_done)
          Positioned(
            left: 0,
            right: 0,
            top: l.moons + 20,
            height: 40,
            child: Semantics(label: '${_p.shown.join(', ')}, ${picked == null ? 'what comes next?' : _p.answer}'),
          ),
        if (_done)
          Positioned(
            left: 24,
            right: 24,
            top: l.moons + 24,
            bottom: size.height - l.floor + 40,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                children: [
                  Text('$_score / ${SeriesLevels.rounds}', style: skyText(84, 800, width: 76, height: 1.05)),
                  Text('patterns spotted', style: skyText(17, 640)),
                ],
              ),
            ),
          )
        else
          Positioned(
            left: 34,
            right: 34,
            bottom: size.height - l.floor + 8,
            height: 50,
            child: AnimatedOpacity(
              opacity: picked == null ? 0 : 1,
              duration: const Duration(milliseconds: 200),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: size.width - 68),
                  child: Text(
                    picked == null ? ' ' : (picked == _p.answer ? 'Right. ${_p.rule}' : 'Not quite. ${_p.rule}'),
                    textAlign: TextAlign.center,
                    style: skyText(16, 620, height: 1.3).copyWith(color: picked == _p.answer ? const Color(0xFFFFE09A) : c.text),
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          left: 18,
          right: 18,
          bottom: padding.bottom + 12,
          child: _done ? _below() : _answers(),
        ),
      ],
    );
  }

  /// Two rows of two lenses, then Next.
  Widget _answers() => Column(
        children: [
          for (var row = 0; row < 2; row++)
            Padding(
              padding: EdgeInsets.only(top: row == 0 ? 0 : 10),
              child: Row(
                children: [
                  for (var col = 0; col < 2; col++) ...[
                    if (col == 1) const SizedBox(width: 10),
                    Expanded(child: SizedBox(height: 56, child: _option(_p.options[row * 2 + col]))),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: _picked == null ? null : _next,
              child: Text(_round + 1 >= SeriesLevels.rounds ? 'See score' : 'Next'),
            ),
          ),
        ],
      );

  Widget _below() => _stars > 0
      ? WinCard(
          stars: _stars,
          text: (
            title: 'Level $level passed',
            line: _stars == 3 ? 'Every pattern. Sharp.' : 'Get ${_stars == 1 ? 4 : SeriesLevels.rounds} right for ${_stars + 1} stars.',
          ),
          onNext: () => loadLevel(level + 1),
          onReplay: () => loadLevel(level),
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('You need 3 right to pass. Go again.', textAlign: TextAlign.center, style: skyText(15, 640)),
            const SizedBox(height: 12),
            FilledButton(onPressed: () => loadLevel(level), child: const Text('Try again')),
          ],
        );
}

enum _OptionState { idle, right, wrong, faded }

/// An answer: a telescope lens in a brass ring.
class _Lens extends StatelessWidget {
  const _Lens({required this.label, required this.state, required this.onTap});

  final String label;
  final _OptionState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (glass, ring, text) = switch (state) {
      _OptionState.idle => (const [Color(0xFF3C5590), Color(0xFF141C3C)], const [Color(0xFFFFDC94), Color(0xFF7E4E1E)], const Color(0xFFF6F2FF)),
      _OptionState.right => (const [Color(0xFFFFE9A8), Color(0xFFE0A02C)], const [Color(0xFFFFF6D8), Color(0xFFFFC75C)], const Color(0xFF331A08)),
      _OptionState.wrong => (const [Color(0xFF7A3038), Color(0xFF35141E)], const [Color(0xFFFF9A8C), Color(0xFFB83A34)], const Color(0xFFFFD6CE)),
      _OptionState.faded => (const [Color(0xFF20284A), Color(0xFF10142A)], const [Color(0xFF6E5A3C), Color(0xFF3E2C18)], const Color(0xFFA9ACC8)),
    };
    LinearGradient down(List<Color> colors) =>
        LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        gradient: down(ring),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          const BoxShadow(color: Color(0x99000000), blurRadius: 6, offset: Offset(0, 4)),
          if (state == _OptionState.right) const BoxShadow(color: Color(0x99FFC75C), blurRadius: 18),
        ],
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: down(glass), borderRadius: BorderRadius.circular(25)),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(25),
            onTap: state == _OptionState.idle ? onTap : null,
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (state == _OptionState.right || state == _OptionState.wrong) ...[
                    Icon(state == _OptionState.right ? Icons.check_rounded : Icons.close_rounded, size: 20, color: text),
                    const SizedBox(width: 6),
                  ],
                  Text(label, style: ewText(23, 760, width: 84, color: text, height: 1)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
