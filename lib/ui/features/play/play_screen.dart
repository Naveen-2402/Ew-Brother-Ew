import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/games_repository.dart';
import '../../../domain/games.dart';
import '../../../domain/puzzles/progress.dart';
import '../../core/theme.dart';
import '../focus/scene_tools.dart';
import 'game_scene.dart';
import 'ice_slide_screen.dart';
import 'jugs_screen.dart';
import 'make_number_screen.dart';
import 'math_sprint_screen.dart';
import 'riddles_screen.dart';
import 'series_screen.dart';
import 'towers_screen.dart';
import 'twin_walkers_screen.dart';
import 'village_scene.dart';

/// The Play tab: short brain games to reach for instead of another reel, as places in a village
/// (village_scene.dart). Always night, whatever the app's theme.
class PlayScreen extends StatefulWidget {
  const PlayScreen({super.key});

  @override
  State<PlayScreen> createState() => _PlayScreenState();
}

/// One place in the village. [title] has the line breaks of its letters.
typedef _Game = ({String title, String body, LevelProgress? progress, Widget page});

class _PlayScreenState extends State<PlayScreen> with GameLoop<PlayScreen> {
  /// Stars that light every window of a place: 30 levels, all perfect.
  static const _fullStars = 90;

  bool _seen = false; // drawn once the tab is opened for the first time
  bool _ready = false; // shaders loaded, or known not to run here
  ui.FragmentShader? _map;
  ui.FragmentShader? _place;
  ui.FragmentShader? _name;

  int _solved = 0;
  LevelProgress _sprint = LevelProgress.parse('');
  LevelProgress _series = LevelProgress.parse('');
  LevelProgress _ice = LevelProgress.parse('');
  LevelProgress _jugs = LevelProgress.parse('');
  LevelProgress _towers = LevelProgress.parse('');
  LevelProgress _make = LevelProgress.parse('');
  LevelProgress _twin = LevelProgress.parse('');

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Off while another tab or a game is open.
    if (!TickerMode.valuesOf(context).enabled) {
      rest();
      return;
    }
    if (!_seen) {
      _seen = true;
      _loadShaders();
    }
    if (!still) wake();
  }

  Future<void> _loadShaders() async {
    final map = await loadShader('shaders/village_map.frag');
    final place = await loadShader('shaders/village_place.frag');
    final name = await loadShader('shaders/village_name.frag');
    if (!mounted) {
      map?.dispose();
      place?.dispose();
      name?.dispose();
      return;
    }
    setState(() {
      _ready = true;
      _map = map;
      _place = place;
      _name = name;
    });
  }

  @override
  void dispose() {
    _map?.dispose();
    _place?.dispose();
    _name?.dispose();
    super.dispose();
  }

  /// Only smoke, fires and fireflies: they follow [time].
  @override
  bool step(double dt) => false;

  Future<void> _load() async {
    final repo = context.read<GamesRepository>();
    final sprint = await repo.getText(GamesRepository.sprintStars);
    final series = await repo.getText(GamesRepository.seriesStars);
    final mask = await repo.get(GamesRepository.riddlesSolved);
    final ice = await repo.getText(GamesRepository.iceStars);
    final jugs = await repo.getText(GamesRepository.jugsStars);
    final towers = await repo.getText(GamesRepository.towersStars);
    final make = await repo.getText(GamesRepository.makeStars);
    final twin = await repo.getText(GamesRepository.twinStars);
    if (!mounted) return;
    setState(() {
      _sprint = LevelProgress.parse(sprint);
      _series = LevelProgress.parse(series);
      _solved = solvedCount(mask);
      _ice = LevelProgress.parse(ice);
      _jugs = LevelProgress.parse(jugs);
      _towers = LevelProgress.parse(towers);
      _make = LevelProgress.parse(make);
      _twin = LevelProgress.parse(twin);
    });
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    if (!mounted) return;
    _load(); // new best scores
  }

  /// In the order of the places on the map.
  List<_Game> get _games => [
        (
          title: 'Ice Slide',
          body: 'Slide over the frozen lake and stop on the flag.',
          progress: _ice,
          page: const NightTheme(child: IceSlideScreen()),
        ),
        (
          title: 'Jugs',
          body: 'Measure an exact amount with jugs that have no markings.',
          progress: _jugs,
          page: const NightTheme(child: JugsScreen()),
        ),
        (
          title: 'Towers',
          body: 'Pure logic: each edge must see the right number of towers.',
          progress: _towers,
          page: const NightTheme(child: TowersScreen()),
        ),
        (
          title: 'Make the\nNumber',
          body: 'Fuse every number with + − × ÷ to hit the target.',
          progress: _make,
          page: const NightTheme(child: MakeNumberScreen()),
        ),
        (
          title: 'Twin\nWalkers',
          body: 'One swipe moves fire and moon, one of them mirrored.',
          progress: _twin,
          page: const NightTheme(child: TwinWalkersScreen()),
        ),
        (
          title: 'Math\nSprint',
          body: '60 seconds of mental maths per level.',
          progress: _sprint,
          page: const NightTheme(child: MathSprintScreen()),
        ),
        (
          title: 'What comes\nnext',
          body: 'Spot the pattern in number series.',
          progress: _series,
          page: const NightTheme(child: SeriesScreen()),
        ),
        (
          title: 'Think\ndifferent',
          body: 'Riddles that need a sideways look.',
          progress: null,
          page: const NightTheme(child: RiddlesScreen()),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    return NightTheme(
      child: ColoredBox(
        color: const Color(0xFF0A1220),
        child: !_seen || !_ready
            ? const SizedBox.expand()
            // Bigger text gets taller rows, up to a point.
            : MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.5,
                child: LayoutBuilder(builder: (context, box) => _village(context, box.maxWidth)),
              ),
      ),
    );
  }

  Widget _village(BuildContext context, double width) {
    final games = _games;
    final l = VillageLayout(
      width: width,
      top: MediaQuery.paddingOf(context).top,
      foot: MediaQuery.paddingOf(context).bottom,
      text: MediaQuery.textScalerOf(context).scale(100) / 100,
    );
    final lights = [
      for (final g in games)
        g.progress == null ? villageLight(_solved, riddles.length) : villageLight(g.progress!.totalStars, _fullStars),
    ];
    return NotificationListener<ScrollStartNotification>(
      onNotification: (_) {
        if (!still) wake();
        return false;
      },
      child: SingleChildScrollView(
        child: SizedBox(
          width: width,
          height: l.height,
          child: Stack(
            children: [
              Positioned.fill(
                child: StillPicture(
                  painter: VillagePainter(layout: l, lights: lights, map: _map, place: _place),
                  id: (l.row, l.height, lights.map((v) => v.toStringAsFixed(3)).join(' ')),
                  color: const Color(0xFF0A1220),
                ),
              ),
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: VillageLifePainter(layout: l, lights: lights, time: () => time, repaint: frame),
                  ),
                ),
              ),
              Positioned(
                left: 20,
                top: MediaQuery.paddingOf(context).top + 16,
                width: width * 0.66,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Play', style: skyText(28, 760, width: 88)),
                    const SizedBox(height: 4),
                    Text('Two minutes for your brain instead of twenty for the feed.', style: skyText(13.5, 480, height: 1.3)),
                    const SizedBox(height: 2),
                    Text('Every star lights a window.', style: skyText(13.5, 640, height: 1.3)),
                  ],
                ),
              ),
              for (var i = 0; i < games.length; i++) ...[
                // The building opens the game too; the words speak for both.
                Positioned.fromRect(
                  rect: Rect.fromCenter(center: l.at(i), width: l.scale * 2.1, height: l.row * 0.8),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: () => _open(games[i].page),
                  ),
                ),
                Positioned.fromRect(
                  rect: l.sign(i),
                  child: OverflowBox(
                    maxHeight: double.infinity,
                    child: _Words(
                      place: i,
                      left: l.left(i),
                      heading: i == 0 ? 'Endless puzzles' : (i == 5 ? 'Quick games' : null),
                      game: games[i],
                      light: lights[i],
                      letters: _name,
                      width: l.sign(i).width,
                      unit: l.unit,
                      solvedRiddles: _solved,
                      onTap: () => _open(games[i].page),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// How many riddles are marked solved in the stored bit mask.
int solvedCount(int mask) {
  var n = 0;
  for (var i = 0; i < riddles.length; i++) {
    if ((mask & (1 << i)) != 0) n++;
  }
  return n;
}

/// Beside a place, against the side of its building: its name in letters made of what the game is made of, what you do
/// there and how far you are, straight on the meadow. A lantern lights once you've started.
class _Words extends StatefulWidget {
  const _Words({
    required this.place,
    required this.left,
    required this.heading,
    required this.game,
    required this.light,
    required this.letters,
    required this.width,
    required this.unit,
    required this.solvedRiddles,
    required this.onTap,
  });

  final int place;

  /// The building stands on the left of the words.
  final bool left;

  /// Opens a new part of the village.
  final String? heading;
  final _Game game;
  final double light;
  final ui.FragmentShader? letters;
  final double width;
  final double unit;
  final int solvedRiddles;
  final VoidCallback onTap;

  @override
  State<_Words> createState() => _WordsState();
}

class _WordsState extends State<_Words> {
  bool _pressed = false;

  void _press(bool on) => setState(() => _pressed = on);

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final game = widget.game;
    final p = game.progress;
    final started = p == null ? widget.solvedRiddles > 0 : p.solvedCount > 0;
    final level = p == null
        ? '${widget.solvedRiddles} of ${riddles.length} solved'
        : (started ? 'Level ${p.unlocked}  ·  ${p.totalStars}' : 'Start at level 1');
    final scale = MediaQuery.textScalerOf(context).scale(100) / 100;
    final (fontSize, box) = NamePainter.fit(
      game.title,
      (game.title.contains('\n') ? 33 : 42) * math.max(widget.unit, scale),
      widget.width - 4,
    );
    final align = widget.left ? TextAlign.left : TextAlign.right;
    final heading = widget.heading;
    final color = started ? c.warn : c.text.withValues(alpha: 0.85);
    return Semantics(
      button: true,
      label: '${heading == null ? '' : '$heading. '}${game.title.replaceAll('\n', ' ')}. ${game.body} $level${p != null && started ? ' stars' : ''}',
      excludeSemantics: true,
      onTap: widget.onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.95 : 1,
          duration: const Duration(milliseconds: 110),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: widget.left ? CrossAxisAlignment.start : CrossAxisAlignment.end,
            children: [
              // As wide as the words may be, so they all start at the same edge.
              SizedBox(width: widget.width),
              if (heading != null) ...[
                Text(heading, style: skyText(13, 640)),
                const SizedBox(height: 5),
              ],
              RepaintBoundary(
                child: CustomPaint(
                  size: box,
                  painter: NamePainter(
                    place: widget.place,
                    name: game.title,
                    fontSize: fontSize,
                    light: widget.light,
                    shader: widget.letters,
                    align: align,
                  ),
                ),
              ),
              SizedBox(height: fontSize * 0.13 + 7),
              Text(game.body, textAlign: align, style: skyText(13, 520, height: 1.3)),
              const SizedBox(height: 7),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CustomPaint(size: const Size(14, 20), painter: LanternPainter(lit: started)),
                  const SizedBox(width: 8),
                  Flexible(child: Text(level, style: skyText(13.5, 700).copyWith(color: color))),
                  if (p != null && started) ...[
                    const SizedBox(width: 3),
                    Icon(Icons.star_rounded, size: 15, color: color),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
