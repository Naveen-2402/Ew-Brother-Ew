import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/games_repository.dart';
import '../../../domain/games.dart';
import '../../../domain/puzzles/progress.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../focus/scene_tools.dart';
import 'ice_slide_screen.dart';
import 'jugs_screen.dart';
import 'make_number_screen.dart';
import 'math_sprint_screen.dart';
import 'riddles_screen.dart';
import 'series_screen.dart';
import 'towers_screen.dart';
import 'twin_walkers_screen.dart';

/// The Play tab: short brain games to reach for instead of another reel.
class PlayScreen extends StatefulWidget {
  const PlayScreen({super.key});

  @override
  State<PlayScreen> createState() => _PlayScreenState();
}

class _PlayScreenState extends State<PlayScreen> {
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

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
            child: Text('Play', style: context.type.headlineMedium),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text(
              'Two minutes for your brain instead of twenty for the feed.',
              style: context.type.bodyMedium?.copyWith(color: c.muted),
            ),
          ),
          const _Section('Endless puzzles'),
          FadeSlideIn(
            index: 0,
            child: _GameCard(
              icon: Icons.ac_unit_rounded,
              color: c.shorts,
              title: 'Ice Slide',
              body: 'Slide on ice and stop on the flag. The obvious move is never the answer.',
              progress: _ice,
              onTap: () => _open(const NightTheme(child: IceSlideScreen())),
            ),
          ),
          FadeSlideIn(
            index: 1,
            child: _GameCard(
              icon: Icons.water_drop_rounded,
              color: c.good,
              title: 'Jugs',
              body: 'Measure an exact amount with jugs that have no markings.',
              progress: _jugs,
              onTap: () => _open(const NightTheme(child: JugsScreen())),
            ),
          ),
          FadeSlideIn(
            index: 2,
            child: _GameCard(
              icon: Icons.apartment_rounded,
              color: c.warn,
              title: 'Towers',
              body: 'Pure logic: place the towers so each edge sees the right number. One answer, no guessing.',
              progress: _towers,
              onTap: () => _open(const TowersScreen()),
            ),
          ),
          FadeSlideIn(
            index: 3,
            child: _GameCard(
              icon: Icons.calculate_rounded,
              color: c.insta,
              title: 'Make the Number',
              body: 'Combine every number with + − × ÷ to hit the target exactly.',
              progress: _make,
              onTap: () => _open(const MakeNumberScreen()),
            ),
          ),
          FadeSlideIn(
            index: 4,
            child: _GameCard(
              icon: Icons.compare_arrows_rounded,
              color: c.shorts,
              title: 'Twin Walkers',
              body: 'One swipe moves two orbs, one of them mirrored. Use the walls to line them up.',
              progress: _twin,
              onTap: () => _open(const TwinWalkersScreen()),
            ),
          ),
          const _Section('Quick games'),
          FadeSlideIn(
            index: 5,
            child: _GameCard(
              icon: Icons.bolt_rounded,
              color: c.warn,
              title: 'Math Sprint',
              body: '60 seconds of mental maths per level. Each level a little harder.',
              progress: _sprint,
              onTap: () => _open(const MathSprintScreen()),
            ),
          ),
          FadeSlideIn(
            index: 6,
            child: _GameCard(
              icon: Icons.timeline_rounded,
              color: c.shorts,
              title: 'What comes next',
              body: 'Spot the pattern in number series, level after level.',
              progress: _series,
              onTap: () => _open(const SeriesScreen()),
            ),
          ),
          FadeSlideIn(
            index: 7,
            child: _GameCard(
              icon: Icons.psychology_alt_rounded,
              color: c.insta,
              title: 'Think different',
              body: 'Lateral-thinking and logic puzzles, with a hint when you\'re stuck.',
              stat: '$_solved of ${riddles.length} solved',
              onTap: () => _open(const RiddlesScreen()),
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 2),
      child: Text(title.toUpperCase(), style: ewText(12, 680, color: context.ew.muted, letterSpacing: 1.1)),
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

class _GameCard extends StatelessWidget {
  const _GameCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
    required this.onTap,
    this.progress,
    this.stat,
  }) : assert((progress == null) != (stat == null));

  final IconData icon;
  final Color color;
  final String title;
  final String body;
  final VoidCallback onTap;

  /// Endless games: "Continue at level 12 · 30" and a star icon. Others: [stat].
  final LevelProgress? progress;
  final String? stat;

  Widget _statLine(TextStyle style) {
    final p = progress;
    if (p == null) return Text(stat!, style: style);
    if (p.solvedCount == 0) return Text('Start at level 1', style: style);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text('Continue at level ${p.unlocked}  ·  ${p.totalStars}', style: style)),
        const SizedBox(width: 3),
        Icon(Icons.star_rounded, size: 15, color: color),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Material(
        color: c.surface,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(icon, color: color, size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: context.type.titleMedium),
                      const SizedBox(height: 2),
                      Text(body, style: context.type.bodySmall),
                      const SizedBox(height: 8),
                      _statLine(ewText(13, 700, color: color)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: c.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
