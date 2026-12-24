import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../data/games_repository.dart';
import '../../../domain/games.dart';
import '../../app_controller.dart';
import '../../core/theme.dart';
import '../focus/scene_tools.dart';
import 'game_scene.dart';
import 'letter_scene.dart';
import 'puzzle_common.dart';

/// One puzzle at a time: think, take a hint if needed, then reveal the answer.
/// "I got it" marks the puzzle solved (kept as a bit mask, one bit per puzzle). The picture is in
/// letter_scene.dart.
class RiddlesScreen extends StatefulWidget {
  const RiddlesScreen({super.key});

  @override
  State<RiddlesScreen> createState() => _RiddlesScreenState();
}

class _RiddlesScreenState extends State<RiddlesScreen> with GameLoop<RiddlesScreen> {
  int _index = 0;
  bool _hint = false;
  bool _answer = false;
  int _mask = 0;
  bool _loaded = false;
  bool _drawn = false; // shaders loaded, or known not to run here
  ui.FragmentShader? _desk;
  ui.FragmentShader? _paper;

  @override
  void initState() {
    super.initState();
    context.read<AppController>().bridge.loadSounds();
    _loadShaders();
    context.read<GamesRepository>().get(GamesRepository.riddlesSolved).then((m) {
      if (!mounted) return;
      setState(() {
        _mask = m;
        _loaded = true;
        // Start at the first puzzle not solved yet.
        final first = List.generate(riddles.length, (i) => i).where((i) => !_solved(i));
        _index = first.isEmpty ? 0 : first.first;
      });
    });
  }

  Future<void> _loadShaders() async {
    final desk = await loadShader('shaders/desk.frag');
    final paper = await loadShader('shaders/letter.frag');
    if (!mounted) {
      desk?.dispose();
      paper?.dispose();
      return;
    }
    setState(() {
      _drawn = true;
      _desk = desk;
      _paper = paper;
    });
    wake();
  }

  @override
  void dispose() {
    _desk?.dispose();
    _paper?.dispose();
    super.dispose();
  }

  /// Only the candle: it follows [time].
  @override
  bool step(double dt) => false;

  /// Counts the page turns, so a letter opened by hand is never skipped.
  int _turned = 0;

  bool _solved(int i) => (_mask & (1 << i)) != 0;

  void _go(int delta) {
    _turned++;
    setState(() {
      _index = (_index + delta) % riddles.length;
      if (_index < 0) _index += riddles.length;
      _hint = false;
      _answer = false;
    });
    gameSound(context, 'paper');
    wake();
  }

  Future<void> _markSolved() async {
    HapticFeedback.mediumImpact();
    final repo = context.read<GamesRepository>();
    final now = _index;
    final turned = _turned;
    setState(() => _mask |= 1 << now);
    gameSound(context, 'win');
    wake();
    await repo.set(GamesRepository.riddlesSolved, _mask);
    // Time to see the postmark land.
    if (!still) await Future<void>.delayed(const Duration(milliseconds: 1100));
    if (mounted && _turned == turned) _go(1);
  }

  void _break() {
    HapticFeedback.lightImpact();
    gameSound(context, 'seal');
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final count = List.generate(riddles.length, (i) => i).where(_solved).length;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Think different'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text('$count / ${riddles.length}', style: skyText(16, 720).copyWith(color: c.warn)),
            ),
          ),
        ],
      ),
      body: !_loaded || !_drawn
          ? const SizedBox.shrink()
          : LayoutBuilder(builder: (context, box) => _scene(box.biggest, MediaQuery.paddingOf(context))),
    );
  }

  Widget _scene(Size size, EdgeInsets padding) {
    final candle = candleAt(size, padding.top);
    final solved = _solved(_index);
    return Stack(
      children: [
        Positioned.fill(
          child: StillPicture(
            painter: DeskPainter(candle: candle, desk: _desk),
            id: candle,
            color: const Color(0xFF22130D),
          ),
        ),
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(painter: CandlePainter(at: candle, time: () => time, repaint: frame)),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(top: padding.top, bottom: padding.bottom),
          child: Column(
            children: [
              // Next to the candle.
              SizedBox(
                height: 58,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 20, right: 90),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Letter ${_index + 1} of ${riddles.length}', style: skyText(20, 740, width: 88)),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 380),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.topCenter,
                        children: [...previous, ?current],
                      ),
                      transitionBuilder: (child, t) => FadeTransition(
                        opacity: t,
                        child: SlideTransition(
                          position: Tween(begin: const Offset(0.5, 0.06), end: Offset.zero).animate(t),
                          child: child,
                        ),
                      ),
                      child: Column(
                        key: ValueKey(_index),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: _letter(_index, solved),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                child: Row(
                  children: [
                    IconButton.outlined(
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0x99130E12),
                        side: const BorderSide(color: Color(0x66F2ECE3), width: 1.5),
                        minimumSize: const Size(52, 52),
                      ),
                      tooltip: 'Previous',
                      onPressed: () => _go(-1),
                      icon: Icon(Icons.chevron_left_rounded, color: context.ew.text),
                    ),
                    const SizedBox(width: 10),
                    if (_answer && !solved) ...[
                      Expanded(child: FilledButton(onPressed: _markSolved, child: const Text('I got it'))),
                      const SizedBox(width: 10),
                    ],
                    Expanded(child: OutlinedButton(style: onDark, onPressed: () => _go(1), child: const Text('Next'))),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The riddle, then the hint and the answer: closed envelopes side by side, or notes once opened.
  List<Widget> _letter(int index, bool solved) {
    final riddle = riddles[index];
    return [
      Sheet(
        paper: _paper,
        seed: index,
        padding: const EdgeInsets.fromLTRB(22, 20, 20, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.topRight,
              child: Semantics(
                label: solved ? 'Solved' : null,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: solved ? 1 : 0),
                  duration: Duration(milliseconds: still ? 0 : 260),
                  builder: (context, mark, _) => CustomPaint(
                    size: const Size(48, 56),
                    painter: StampPainter(mark: mark, number: index),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(riddle.question, style: ewText(20.5, 600, color: inkColor, height: 1.36)),
          ],
        ),
      ),
      const SizedBox(height: 16),
      if (_hint) ...[_note(index + 5, Icons.lightbulb_rounded, 'Hint', _amber, riddle.hint), const SizedBox(height: 12)],
      if (_answer) ...[_note(index + 9, Icons.mark_email_read_rounded, 'Answer', _red, riddle.answer), const SizedBox(height: 12)],
      if (!_hint || !_answer)
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (!_hint)
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 210),
                  child: Envelope(
                    key: ValueKey('hint $index'),
                    paper: _paper,
                    seed: index + 3,
                    wax: _amber,
                    label: 'Hint',
                    onTap: _break,
                    onOpened: () => setState(() => _hint = true),
                  ),
                ),
              ),
            if (!_hint && !_answer) const SizedBox(width: 14),
            if (!_answer)
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 210),
                  child: Envelope(
                    key: ValueKey('answer $index'),
                    paper: _paper,
                    seed: index + 6,
                    wax: _red,
                    label: 'Show answer',
                    onTap: _break,
                    onOpened: () => setState(() => _answer = true),
                  ),
                ),
              ),
          ],
        ),
    ];
  }

  static const _amber = Color(0xFFD98A1E);
  static const _red = Color(0xFFB3242C);

  /// What was in an envelope.
  Widget _note(int seed, IconData icon, String title, Color color, String text) => TweenAnimationBuilder<double>(
        tween: Tween(begin: still ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        builder: (context, t, child) => Opacity(
          opacity: t,
          child: Transform.translate(offset: Offset(0, (1 - t) * 34), child: child),
        ),
        child: Sheet(
          paper: _paper,
          seed: seed,
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: Color.lerp(color, Colors.black, 0.2), size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: ewText(13.5, 740, color: Color.lerp(color, Colors.black, 0.35))),
                    const SizedBox(height: 2),
                    Text(text, style: ewText(16.5, 560, color: inkColor, height: 1.36)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
