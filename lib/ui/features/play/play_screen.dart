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

/// One place in the village.
typedef _Game = ({String title, String body, LevelProgress? progress, Widget page});

class _PlayScreenState extends State<PlayScreen> with GameLoop<PlayScreen> {
  /// Stars that light every window of a place: 30 levels, all perfect.
  static const _fullStars = 90;

  bool _seen = false; // drawn once the tab is opened for the first time
  bool _ready = false; // shaders loaded, or known not to run here
  ui.FragmentShader? _map;
  ui.FragmentShader? _place;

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
    if (!mounted) {
      map?.dispose();
      place?.dispose();
      return;
    }
    setState(() {
      _ready = true;
      _map = map;
      _place = place;
    });
  }

  @override
  void dispose() {
    _map?.dispose();
    _place?.dispose();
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
          title: 'Make the Number',
          body: 'Fuse every number with + − × ÷ to hit the target.',
          progress: _make,
          page: const NightTheme(child: MakeNumberScreen()),
        ),
        (
          title: 'Twin Walkers',
          body: 'One swipe moves fire and moon, one of them mirrored.',
          progress: _twin,
          page: const NightTheme(child: TwinWalkersScreen()),
        ),
        (
          title: 'Math Sprint',
          body: '60 seconds of mental maths per level.',
          progress: _sprint,
          page: const MathSprintScreen(),
        ),
        (
          title: 'What comes next',
          body: 'Spot the pattern in number series.',
          progress: _series,
          page: const SeriesScreen(),
        ),
        (
          title: 'Think different',
          body: 'Riddles that need a sideways look.',
          progress: null,
          page: const RiddlesScreen(),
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
                  id: (l.row, lights.map((v) => v.toStringAsFixed(3)).join(' ')),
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
                // The building opens the game too; the sign speaks for both.
                Positioned.fromRect(
                  rect: Rect.fromCenter(center: l.at(i), width: l.scale * 2.1, height: l.row * 0.94),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: () => _open(games[i].page),
                  ),
                ),
                Positioned.fromRect(
                  rect: l.sign(i),
                  child: Center(
                    child: _Sign(
                      game: games[i],
                      group: switch (i) { 0 => 'Endless puzzles', 5 => 'Quick games', _ => null },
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

/// The sign across the path from a place: its name, what you do there and how far you are.
class _Sign extends StatelessWidget {
  const _Sign({required this.game, required this.group, required this.solvedRiddles, required this.onTap});

  final _Game game;

  /// Shown above the first game of its kind.
  final String? group;
  final int solvedRiddles;
  final VoidCallback onTap;

  /// "Level 12 · 30" and a star for the endless games.
  Widget _stat(Color color) {
    final style = ewText(13, 700, color: color);
    final p = game.progress;
    if (p == null) return Text('$solvedRiddles of ${riddles.length} solved', style: style);
    if (p.solvedCount == 0) return Text('Start at level 1', style: style);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text('Level ${p.unlocked}  ·  ${p.totalStars}', style: style)),
        const SizedBox(width: 3),
        Icon(Icons.star_rounded, size: 15, color: color, semanticLabel: 'stars'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final group = this.group;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (group != null)
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 5),
            child: Text(group, style: skyText(12.5, 680)),
          ),
        Material(
          color: const Color(0xD9101826),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0x40BFD0F0)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 11, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(game.title, style: ewText(16.5, 720, color: c.text, height: 1.2)),
                  const SizedBox(height: 3),
                  Text(game.body, style: ewText(12.5, 460, color: c.text.withValues(alpha: 0.78), height: 1.3)),
                  const SizedBox(height: 7),
                  _stat(c.warn),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
