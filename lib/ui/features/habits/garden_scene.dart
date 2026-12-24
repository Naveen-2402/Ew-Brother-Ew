import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../../domain/models.dart';
import '../../core/theme.dart';
import '../play/game_scene.dart';
import '../today/sky_scene.dart';

/// The Habits page is one garden: the sky and the fence on top, then a strip of lawn per habit with
/// its plant on the left: a flower, a little tree or a pineapple with a face. The plant is as big as
/// the streak has grown it. Every tick of today is a drop of water: the bud opens, the tree blossoms,
/// the pineapple wakes up and climbs out of the earth. It sleeps under a glass bell while the habit is
/// paused. The wooden tag in front has the habit's icon and its streak.

/// How big a plant is (0 to 1) after a [streak] of days. The first day grows it from a seed to a small
/// plant, step by step with the ticks ([GardenStage.set]); later days make it bigger, fast at first.
double plantSize(int streak) => streak <= 0 ? 0 : 0.62 + 0.38 * (1 - math.exp(-(streak - 1) / 16));

/// How much of today is done, 0 to 1.
double todayShare(HabitStatus h) => h.doneToday ? 1 : (h.count / math.max(1, h.habit.target)).clamp(0.0, 0.95);

/// Where a plant stands in its strip of lawn, in px.
class PlantSpot {
  PlantSpot(double width) : wide = (width * 0.27).clamp(76.0, 128.0);

  /// The room on the left that belongs to the plant.
  final double wide;

  /// Size of the plant.
  double get scale => wide / 94;

  /// A strip has to be this high for a grown plant under its glass.
  double get height => 104 * scale + 36;

  /// The foot of the plant in a strip that is [tall].
  Offset foot(double tall) => Offset(wide / 2, math.min(tall - 30, tall / 2 + 52 * scale));
}

/// By day the lawn is bright and has dark words on it, from dusk to dawn it's the other way round.
bool brightLawn(SkyLight l) => l.day > 0.5;

/// The lawn is mown in stripes, one per habit.
Color lawnColor(SkyLight l, {required bool odd}) => brightLawn(l)
    ? mixColor(
        odd ? const Color(0xFF94C97A) : const Color(0xFF86BE6C),
        odd ? const Color(0xFFB4C274) : const Color(0xFFA6B566),
        l.glow,
      )
    : mixColor(
        odd ? const Color(0xFF23424A) : const Color(0xFF1B353F),
        odd ? const Color(0xFF434F36) : const Color(0xFF39452F),
        l.glow,
      );

/// The colours of the words on the lawn.
const nightLawn = EwColors(
  bg: Color(0xFF1B353F),
  surface: Color(0xFF2A4A52),
  surfaceHigh: Color(0xFF48696C),
  text: Color(0xFFF2ECE3),
  muted: Color(0xFFB8D0C8),
  good: Color(0xFFA6E38E),
  warn: Color(0xFFFFC46A),
  bad: Color(0xFFFF8A84),
  insta: Color(0xFFF58BB0),
  shorts: Color(0xFF8EC9FF),
  onAccent: Color(0xFF13251A),
);

const dayLawn = EwColors(
  bg: Color(0xFF86BE6C),
  surface: Color(0xFFA6D690),
  surfaceHigh: Color(0xFF6CA456),
  text: Color(0xFF0C2612),
  muted: Color(0xFF1C3F21),
  good: Color(0xFF0F4A22),
  warn: Color(0xFF643000),
  bad: Color(0xFF7A1410),
  insta: Color(0xFF7A1F42),
  shorts: Color(0xFF0E3F70),
  onAccent: Color(0xFFF2FFE8),
);

class Plant {
  Plant(this.id, [this.form = PlantForm.flower]);

  final int id;
  PlantForm form;

  /// Of the flowers: 0 sunflower, 1 lavender, 2 tulips, 3 roses, 4 daisies, 5 bellflower. For trees
  /// and pineapples the colour of the blossoms. A habit keeps its kind.
  int get kind => id % 6;

  /// All 0 to 1: how big, how far today has opened it, how fast asleep.
  double size = 0;
  double open = 0;
  double sleep = 0;

  double _size = 0;
  double _open = 0;
  double _sleep = 0;

  bool done = false;
  int _ticks = 0;

  /// Seconds since it was watered.
  double watered = 9;

  /// The painted crown of a tree (hundreds of leaves and petals), kept while it stays the same.
  ui.Image? _crown;
  Object? _crownKey;

  /// [share] of the way to a plant in bloom after [streak] days.
  void show(int streak, double share) {
    size = plantSize(streak) * share;
    open = streak > 0 ? share : 0;
  }

  void dispose() {
    _crown?.dispose();
    _crown = null;
    _crownKey = null;
  }
}

/// The plants on their way to what the habits say.
class GardenStage {
  final _plants = <int, Plant>{};
  List<Plant> plants = const [];

  void set(List<HabitStatus> habits, String today) {
    plants = [for (final h in habits) _aim(h, today)];
    _plants.removeWhere((id, p) {
      final gone = habits.every((h) => h.habit.id != id);
      if (gone) p.dispose();
      return gone;
    });
  }

  Plant _aim(HabitStatus h, String today) {
    final known = _plants[h.habit.id];
    final p = known ?? (_plants[h.habit.id] = Plant(h.habit.id));
    final share = todayShare(h);
    final now = plantSize(h.streak);
    // The streak has today in it once it's done. Until then the ticks carry it towards the next size,
    // and what the days before have grown stays.
    final size = h.doneToday ? now : now + (plantSize(h.streak + 1) - now) * share;
    final ticks = h.doneToday ? math.max(h.count, h.habit.target) : h.count;
    if (known != null && ticks > p._ticks) p.watered = 0;
    return p
      ..form = h.habit.plant
      ..done = h.doneToday
      .._ticks = ticks
      .._size = size
      .._open = h.dueToday || h.count > 0 ? share : math.max(0.7, share) // half open on a rest day
      .._sleep = h.habit.pausedOn(today) == null ? 0 : 1;
  }

  void dispose() {
    for (final p in _plants.values) {
      p.dispose();
    }
  }

  /// Moves everything by [dt] seconds. Returns whether anything still moves.
  bool step(double dt) {
    var moving = false;
    double ease(double v, double to, double speed) {
      final away = to - v;
      if (away.abs() < 0.004) return to;
      moving = true;
      return v + away * math.min(1.0, dt * speed);
    }

    for (final p in plants) {
      p
        ..size = ease(p.size, p._size, 2.2)
        ..open = ease(p.open, p._open, 4)
        ..sleep = ease(p.sleep, p._sleep, 3);
      if (p.watered < 1.2) {
        p.watered += dt;
        moving = true;
      }
    }
    return moving;
  }
}

/// The top of the page: the sky and the garden fence, with [child] (the title) on them.
class GardenSky extends StatelessWidget {
  const GardenSky({super.key, required this.child});

  final Widget child;

  /// Lawn below the horizon.
  static const _land = 22.0;

  @override
  Widget build(BuildContext context) {
    final text = MediaQuery.textScalerOf(context).scale(100) / 100;
    final top = MediaQuery.paddingOf(context).top;
    return SizedBox(
      height: top + 84 + 26 * math.max(1.0, text) + _land,
      child: Stack(
        children: [
          Positioned.fill(
            child: SkyScene(
              land: _land,
              path: SkyPath(span: 0.17, top: top), // under the status bar, left of the button
              front: (light, _, _) => RepaintBoundary(child: CustomPaint(painter: GardenFencePainter(light: light, land: _land))),
            ),
          ),
          Positioned(left: 0, right: 0, top: top, child: child),
        ],
      ),
    );
  }
}

/// The hills behind the garden, the first grass and the fence.
class GardenFencePainter extends CustomPainter {
  GardenFencePainter({required this.light, required this.land}) : super(repaint: light);

  final ValueListenable<SkyLight> light;
  final double land;

  @override
  void paint(Canvas canvas, Size size) {
    final l = light.value;
    final w = size.width;
    final hz = size.height - land;
    canvas.drawPath(
      hills(size, hz + 2, 30, 75, 0.4),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, hz - 30), Offset(0, hz), [
          l.tint(const Color(0xFF2C3260), const Color(0xFF8A4E6E), const Color(0xFF6FA3B4)),
          l.tint(const Color(0xFF2A3560), const Color(0xFF9A5C64), const Color(0xFF8FBCB4)),
        ]),
    );
    canvas.drawPath(
      hills(size, hz + 10, 18, 52, 2.2),
      Paint()..color = l.tint(const Color(0xFF1A2A48), const Color(0xFF573A54), const Color(0xFF4E8A6A)),
    );
    canvas.drawRect(Rect.fromLTRB(0, hz + 4, w, size.height), Paint()..color = lawnColor(l, odd: false));
    _fence(canvas, l, w, hz + 10);
  }

  void _fence(Canvas canvas, SkyLight l, double w, double y) {
    Color wood(Color c) => l.tint(mixColor(c, const Color(0xFF1A2448), 0.55), mixColor(c, const Color(0xFF6A3A48), 0.40), c);
    final rail = [wood(const Color(0xFFF2E8DA)), wood(const Color(0xFFB8A894))];
    for (final dy in const [-17.0, -8.0]) {
      canvas.drawRect(
        Rect.fromLTWH(0, y + dy, w, 3.4),
        Paint()..shader = ui.Gradient.linear(Offset(0, y + dy), Offset(0, y + dy + 3.4), rail),
      );
    }
    final board = [wood(const Color(0xFFFFF8EC)), wood(const Color(0xFFE6DAC8)), wood(const Color(0xFFAA9A88))];
    for (var i = 0; i * 13 < w + 13; i++) {
      final x = i * 13 - 3 + 2 * pick(i, 9);
      final h = 25 + 2.5 * pick(i, 10);
      canvas.drawPath(
        Path()
          ..addPolygon([
            Offset(x, y + 2),
            Offset(x, y - h + 5),
            Offset(x + 3.6, y - h),
            Offset(x + 7.2, y - h + 5),
            Offset(x + 7.2, y + 2),
          ], true),
        Paint()..shader = ui.Gradient.linear(Offset(x, 0), Offset(x + 7.2, 0), board, const [0, 0.55, 1]),
      );
    }
  }

  @override
  bool shouldRepaint(GardenFencePainter old) => old.land != land;
}

/// One strip of lawn. With a [tag] (icon and streak) there is a plant's bed in it, too.
class LawnPainter extends CustomPainter {
  LawnPainter({required this.light, required this.index, this.tag});

  final SkyLight light;

  /// Counted from the fence, 0 first.
  final int index;
  final (IconData, int)? tag;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = lawnColor(light, odd: index == 0 ? false : index.isEven));
    if (index > 0) {
      canvas.drawPath(
        Path()
          ..moveTo(0, 8)
          ..quadraticBezierTo(w / 2, -4, w, 8)
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close(),
        Paint()..color = lawnColor(light, odd: index.isOdd),
      );
    }
    paintGrass(canvas, light, w, 12, h, (w * h / 420).round(), seed: index * 11, even: true);

    // Small flowers, clear of the words.
    final spot = PlantSpot(w);
    for (var i = 0; i < 7; i++) {
      final across = scatter(i, 21 + index * 11);
      final at = Offset(
        i.isEven ? across * spot.wide : w - across * 66,
        18 + scatter(i, 22 + index * 11) * (h - 30),
      );
      final petal = light.tint(
        const Color(0xFF8E9CD0),
        const Color(0xFFF0C0A0),
        i.isEven ? const Color(0xFFFFFFFF) : const Color(0xFFFFE27A),
      );
      for (var k = 0; k < 5; k++) {
        canvas.drawCircle(at + Offset.fromDirection(k * 1.257, 1.5), 1.1, Paint()..color = petal);
      }
      canvas.drawCircle(at, 0.9, Paint()..color = const Color(0xFFE0A030));
    }
    final t = tag;
    if (t == null) return;
    paintBed(canvas, light, spot.foot(h), spot.scale, t, index);
  }

  /// A mound of earth with a few stones in it at the [foot] of a plant, and its [tag].
  static void paintBed(Canvas canvas, SkyLight light, Offset foot, double scale, (IconData, int) tag, int seed) {
    _bed(canvas, light, foot, scale, seed);
    _tag(canvas, foot + Offset(0, 13 * math.min(1.0, scale)), tag.$1, tag.$2);
  }

  static void _bed(Canvas canvas, SkyLight light, Offset at, double scale, int seed) {
    Color earth(Color c) => mixColor(c, const Color(0xFF0E1838), (1 - light.day) * (1 - light.glow * 0.6) * 0.30);
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(scale);
    canvas.drawOval(const Rect.fromLTRB(-25, -3.5, 29, 9.5), Paint()..color = const Color(0x4D060A14));
    canvas.drawPath(
      Path()
        ..moveTo(-25, 2)
        ..quadraticBezierTo(-18, -7, 0, -7.5)
        ..quadraticBezierTo(18, -7, 25, 2)
        ..quadraticBezierTo(0, 8, -25, 2),
      Paint()
        ..shader = ui.Gradient.radial(const Offset(-5, -5), 30, [earth(const Color(0xFF85593F)), earth(const Color(0xFF3E281E))]),
    );
    for (var k = 0; k < 14; k++) {
      canvas.drawCircle(
        Offset((pick(k + seed * 5, 40) - 0.5) * 42, -3.4 + 4 * pick(k + seed * 5, 41)),
        0.8 + 0.9 * pick(k, 42),
        Paint()..color = earth(k.isOdd ? const Color(0xFFA87E5E) : const Color(0xFF3A241A)).withValues(alpha: 0.7),
      );
    }
    canvas.restore();
  }

  static void _tag(Canvas canvas, Offset at, IconData icon, int streak) {
    const ink = Color(0xFF3A2210);
    final sign = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: 13, color: ink, height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final days = TextPainter(
      text: TextSpan(text: '$streak', style: ewText(12.5, 740, width: 84, color: ink, height: 1)),
      textDirection: TextDirection.ltr,
    )..layout();
    final wide = sign.width + days.width + 14;
    final board = RRect.fromRectAndRadius(Rect.fromCenter(center: at, width: wide, height: 19), const Radius.circular(4));
    canvas.drawRRect(board.shift(const Offset(1, 2)), Paint()..color = const Color(0x59060A14));
    canvas.drawRRect(
      board,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, board.top),
          Offset(0, board.bottom),
          const [Color(0xFFE9C795), Color(0xFFB98A56)],
        ),
    );
    canvas.drawRRect(
      board.deflate(0.4),
      Paint()
        ..color = const Color(0x99FFF0D2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );
    sign.paint(canvas, Offset(board.left + 5, at.dy - sign.height / 2));
    days.paint(canvas, Offset(board.left + 9 + sign.width, at.dy - days.height / 2));
    sign.dispose();
    days.dispose();
  }

  @override
  bool shouldRepaint(LawnPainter old) => old.light != light || old.index != index || old.tag != tag;
}

const _leafGreen = Color(0xFF4E9A48);
const _white = Color(0xFFFFFFFF);

/// One plant, swaying a little, with a butterfly by day and fireflies at night over its lawn.
class PlantPainter extends CustomPainter {
  PlantPainter({
    required this.plant,
    required this.index,
    required this.light,
    required this.time,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final Plant plant;
  final int index;
  final ValueListenable<SkyLight> light;
  final double Function() time;

  /// Drawn in units: a grown plant is about 80 high and 60 wide.
  late Canvas _c;
  late SkyLight _l;
  double _sleep = 0;

  // Leaves, petals and balls are one shape each, scaled: their paints are kept by colour.
  static final _leaf = Path()
    ..moveTo(0, 0)
    ..quadraticBezierTo(0.42, -1.5, 1, 0)
    ..quadraticBezierTo(0.42, 1, 0, 0);
  static final _rib = Path()
    ..moveTo(0.04, 0)
    ..quadraticBezierTo(0.45, -0.32, 0.92, 0)
    ..quadraticBezierTo(0.45, -0.10, 0.04, 0);
  static final _petal = Path()
    ..moveTo(0, -0.15)
    ..quadraticBezierTo(-1, -0.62, 0, -1)
    ..quadraticBezierTo(1, -0.62, 0, -0.15);
  final _leaves = <Color, (Paint, Paint)>{};
  final _petals = <(Color, Color), Paint>{};
  final _balls = <Color, Paint>{};

  /// Px per unit, for the tree's picture.
  double _scale = 1;

  @override
  void paint(Canvas canvas, Size size) {
    final spot = PlantSpot(size.width);
    paintAt(canvas, spot.foot(size.height), spot.scale);
    _visitors(size, spot, time() % 1000);
  }

  /// Only the plant, its foot [at].
  void paintAt(Canvas canvas, Offset at, double scale) {
    _c = canvas;
    if (_leaves.length + _petals.length + _balls.length > 160) {
      _leaves.clear();
      _petals.clear();
      _balls.clear();
    }
    _l = light.value;
    _scale = scale;
    final now = time() % 1000;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(scale);
    canvas.translate(0, -4);
    _plant(plant, (0.02 + 0.05 * math.sin(now * 1.1 + index * 1.9)) * (1 - plant.sleep), now);
    canvas.restore();
  }

  @override
  bool shouldRepaint(PlantPainter old) => true; // only built again when the habits change

  /// A colour in this light, pale while asleep.
  Color _tone(Color c) {
    final q = mixColor(c, const Color(0xFF8DA0B8), _sleep * 0.62);
    final night = mixColor(q, const Color(0xFF0E1838), (1 - _l.day) * (1 - _l.glow * 0.6) * 0.30);
    return mixColor(night, const Color(0xFF6A3040), _l.glow * 0.14);
  }

  void _plant(Plant p, double sway, double now) {
    _sleep = p.sleep;
    final g = p.size;
    final awake = 1 - p.sleep;
    final happy = p.done ? ((p.open - 0.4) / 0.6).clamp(0.0, 1.0) * awake : 0.0;
    if (happy > 0) paintGlow(_c, Offset(0, -36 * g - 6), 34 + 22 * g, const Color(0xFFFFE48A), (0.20 + 0.16 * (1 - _l.day)) * happy);

    // Watering makes it bounce.
    final bounce = p.watered < 1.2 ? 1 + 0.12 * math.exp(-p.watered * 3.5) * math.sin(p.watered * 14) : 1.0;
    _c.save();
    _c.scale(2 - bounce, bounce);
    final today = p.open * (1 - 0.8 * p.sleep);
    if (p.form == PlantForm.pineapple) {
      _pineapple(p, sway, today, now);
    } else if (g < 0.03) {
      _drawLeaf(0, -1, 7, -2.3, _leafGreen, 0.42);
      _drawLeaf(0, -1, 7, -0.85, _leafGreen, 0.42);
    } else if (p.form == PlantForm.tree) {
      _tree(p, sway, today);
    } else if (g < 0.24) {
      _sprout(g, sway);
    } else {
      final open = today * today; // buds for most of the day, the last ticks open them
      switch (p.kind) {
        case 0:
          _sunflower(g, sway, open);
        case 1:
          _lavender(g, sway, open);
        case 2:
          _tulips(g, sway, open);
        case 3:
          _roses(g, sway, open);
        case 4:
          _daisies(g, sway, open);
        default:
          _bells(g, sway, open);
      }
    }
    _c.restore();

    if (happy > 0) {
      // Dew that sparkles.
      for (var i = 0; i < 5; i++) {
        final at = Offset((pick(i, p.kind + 50) - 0.5) * 30, -8 - pick(i, p.kind + 51) * 66 * g);
        final shine = 0.55 + 0.45 * math.sin(now * 2.3 + i * 2 + p.id);
        paintGlow(_c, at, 5, const Color(0xFFCFEFFF), 0.5 * happy * shine);
        _c.drawCircle(at, 1.1, Paint()..color = const Color(0xFFE1F5FF).withValues(alpha: 0.95 * happy));
      }
    }
    if (p.watered < 1.2) {
      // Rain from a can nobody sees.
      final drop = Paint()..color = const Color(0xFFBFE6FF).withValues(alpha: 0.85 * (1 - p.watered / 1.2));
      for (var i = 0; i < 16; i++) {
        final t = p.watered * 1.7 - pick(i, 60) * 0.7;
        if (t < 0 || t > 1) continue;
        final x = (pick(i, 61) - 0.5) * 44;
        _c.drawOval(Rect.fromCenter(center: Offset(x, -86 + 86 * t * t), width: 1.8, height: 5), drop);
      }
    }
    if (p.sleep > 0.01) {
      final tall = p.form == PlantForm.pineapple ? 62.0 : math.max(34.0, 82 * g + 12);
      _bell(tall, p.form == PlantForm.tree ? 25 + 8 * math.min(1.0, g * 1.4) : 25, p.sleep);
    }
  }

  // ---- Parts.

  void _drawLeaf(double x, double y, double long, double angle, Color color, double fat) {
    final c = _tone(color);
    final (fill, rib) = _leaves[c] ??= (
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, -0.8),
          const Offset(0, 0.6),
          [mixColor(c, const Color(0xFFE8FFB0), 0.38), c, mixColor(c, const Color(0xFF06281A), 0.40)],
          const [0, 0.55, 1],
        ),
      Paint()..color = mixColor(c, const Color(0xFFE8FFC0), 0.45).withValues(alpha: 0.6),
    );
    _c.save();
    _c.translate(x, y);
    _c.rotate(angle);
    _c.scale(long, long * fat);
    _c.drawPath(_leaf, fill);
    _c.drawPath(_rib, rib);
    _c.restore();
  }

  void _ball(double x, double y, double r, Color color) {
    final c = _tone(color);
    final paint = _balls[c] ??= Paint()
      ..shader = ui.Gradient.radial(
        const Offset(-0.35, -0.4),
        1.5,
        [mixColor(c, _white, 0.42), c, mixColor(c, const Color(0xFF1A0820), 0.45)],
        const [0, 0.5, 1],
      );
    _c.save();
    _c.translate(x, y);
    _c.scale(r);
    _c.drawCircle(Offset.zero, 1, paint);
    _c.restore();
  }

  /// [n] petals in a ring, [long] from the middle, half [wide] across.
  void _ring(int n, double long, double wide, Color tip, Color root, double turn, double open) {
    final a = _tone(tip);
    final b = _tone(root);
    final paint = _petals[(a, b)] ??= Paint()
      ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, -1), [b, a]);
    final edge = Paint()
      ..color = mixColor(b, const Color(0xFF401808), 0.35).withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.05;
    for (var i = 0; i < n; i++) {
      _c.save();
      _c.rotate(turn + i * 2 * math.pi / n);
      _c.scale(wide, long * (0.55 + 0.45 * open) * (0.94 + 0.12 * pick(i, 8)));
      _c.drawPath(_petal, paint);
      _c.drawPath(_petal, edge);
      _c.restore();
    }
  }

  void _stem(double h, double bend, double wide, Color color) {
    final path = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(0, -h * 0.5, bend, -h);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    _c.drawPath(
      path,
      p
        ..color = _tone(mixColor(color, const Color(0xFF06281A), 0.35))
        ..strokeWidth = wide,
    );
    _c.drawPath(
      path.shift(Offset(-wide * 0.16, 0)),
      p
        ..color = _tone(mixColor(color, const Color(0xFFE8FFB0), 0.25))
        ..strokeWidth = wide * 0.55,
    );
  }

  /// A point on a stem, [t] from its foot (0) to its top (1).
  static Offset _on(double h, double bend, double t) => Offset(bend * t * t, -h * t);

  void _bud(double r, Color color) {
    final c = _tone(color);
    _c.drawPath(
      Path()
        ..moveTo(0, r * 0.6)
        ..cubicTo(-r * 1.1, r * 0.3, -r * 0.8, -r * 0.9, 0, -r * 1.5)
        ..cubicTo(r * 0.8, -r * 0.9, r * 1.1, r * 0.3, 0, r * 0.6),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(-r, 0),
          Offset(r, 0),
          [mixColor(c, _white, 0.3), mixColor(c, const Color(0xFF200818), 0.35)],
        ),
    );
    _drawLeaf(0, r * 0.6, r * 1.5, -2.0, _leafGreen, 0.3);
    _drawLeaf(0, r * 0.6, r * 1.5, -1.15, _leafGreen, 0.3);
  }

  // ---- Plants. [g]: how big, [s]: sway, [o]: how far open.

  void _sprout(double g, double s) {
    final h = 5 + 44 * g;
    _stem(h, s * h, 1.8, _leafGreen);
    _drawLeaf(s * h, -h, 7 + 22 * g, -2.5 + s, _leafGreen, 0.42);
    _drawLeaf(s * h, -h, 7 + 22 * g, -0.64 + s, _leafGreen, 0.42);
  }

  void _sunflower(double g, double s, double o) {
    final h = 74 * g;
    _stem(h, s * h, 2.2 + 1.6 * g, _leafGreen);
    for (var i = 1; i <= 3; i++) {
      if (h * i * 0.25 < 8) continue;
      final at = _on(h, s * h, i * 0.25);
      _drawLeaf(at.dx, at.dy, (24 - 4 * i) * math.min(1.0, g * 1.3), i.isOdd ? -0.5 : -2.64, _leafGreen, 0.42);
    }
    _c.save();
    _c.translate(s * h, -h);
    _c.rotate(s * 1.2);
    final r = 11 + 10 * g;
    if (g < 0.42 || o < 0.5) {
      // Closed; the first petals look out before it opens.
      if (o > 0.12) _ring(13, r * 0.95, r * 0.19, const Color(0xFFFFD23C), const Color(0xFFE88A10), 0, o * 0.6);
      _bud(5 + 6 * g, const Color(0xFFF2B024));
    } else {
      _ring(16, r, r * 0.20, const Color(0xFFF09A14), const Color(0xFFD87008), 0.2, o);
      _ring(15, r * 0.86, r * 0.19, const Color(0xFFFFD23C), const Color(0xFFF09A14), 0, o);
      _ball(0, 0, r * 0.42, const Color(0xFF6A3A18));
      final dark = Paint()..color = _tone(const Color(0xFF3A1C0A));
      final gold = Paint()..color = _tone(const Color(0xFFB87830));
      for (var i = 0; i < 26; i++) {
        _c.drawCircle(Offset.fromDirection(i * 2.4, r * 0.075 * math.sqrt(i)), 0.8, i % 3 == 0 ? gold : dark);
      }
    }
    _c.restore();
  }

  void _lavender(double g, double s, double o) {
    final n = 3 + (6 * g).round();
    for (var i = 0; i < n; i++) {
      final f = (i - (n - 1) / 2) / (n - 1);
      final h = (66 - 26 * f.abs() - 6 * pick(i, 2)) * g;
      final bend = f * 46 * g + s * h;
      _stem(h, bend, 1.4, const Color(0xFF6A9A6A));
      if (i.isEven) _drawLeaf(f * 3, 0, 18 * g + 5, (f < 0 ? -2.3 : -0.85) - f * 0.4, const Color(0xFF6E9E72), 0.16);
      final m = (4 + 9 * g).round();
      for (var k = 0; k < m; k++) {
        final at = _on(h, bend, 1 - k * 0.042);
        final r = (1.1 + 2.0 * g) * (0.38 + 0.62 * o) * (1 - 0.5 * (k / m - 0.55).abs());
        final c = k.isOdd ? const Color(0xFF9A6CE0) : const Color(0xFF7C50C8);
        _ball(at.dx - r * 0.85, at.dy, r, c);
        _ball(at.dx + r * 0.85, at.dy + 1, r, c);
      }
    }
  }

  static const _tulipColors = [Color(0xFFF0485C), Color(0xFFF58A3A), Color(0xFFE85A9A), Color(0xFFF5B83A), Color(0xFFD8407A)];

  void _tulips(double g, double s, double o) {
    final n = g < 0.45 ? 1 : (g < 0.8 ? 3 : 5);
    for (final i in const [3, 4, 1, 2, 0]) {
      if (i >= n) continue;
      final f = const [0.0, -0.24, 0.24, -0.456, 0.456][i];
      final h = (62 - 36 * f.abs() - 2 * i) * g;
      final bend = f * 46 + s * h;
      _stem(h, bend, 2.4, _leafGreen);
      _drawLeaf(0, 0, 30 * g + 6, -1.92 + f * 1.4, _leafGreen, 0.20);
      _drawLeaf(0, 0, 25 * g + 5, -1.15 + f * 1.4, _leafGreen, 0.20);
      final r = 5.5 + 6.5 * g;
      final w = r * (0.62 + 0.30 * o);
      final c = _tulipColors[i];
      _c.save();
      _c.translate(bend, -h);
      _c.rotate(f * 0.8 + s);
      for (final (dx, color) in [
        (-0.45, mixColor(c, const Color(0xFF40081C), 0.18)),
        (0.45, mixColor(c, const Color(0xFF40081C), 0.30)),
        (0.0, mixColor(c, _white, 0.12)),
      ]) {
        _c.drawPath(
          Path()
            ..moveTo(0, r * 0.25)
            ..cubicTo(dx * w - w * 0.95, r * 0.1, dx * w - w * 0.75, -r * 1.1, dx * w * (1 + 0.6 * o), -r * 1.55)
            ..cubicTo(dx * w + w * 0.75, -r * 1.1, dx * w + w * 0.95, r * 0.1, 0, r * 0.25),
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(0, -r * 1.5),
              Offset(0, r * 0.3),
              [_tone(mixColor(color, const Color(0xFFFFE0C0), 0.35)), _tone(color)],
            ),
        );
      }
      _c.restore();
    }
  }

  void _roses(double g, double s, double o) {
    final h = 52 * g;
    final r = 9 + 19 * g;
    _stem(h * 0.6, s * h * 0.4, 3, const Color(0xFF7A5A3A));
    final x = s * h;
    final y = -h * 0.62 - r * 0.35;
    _c.drawOval(Rect.fromCenter(center: Offset(x, y), width: r * 2, height: r * 1.76), Paint()..color = _tone(const Color(0xFF1E4E30)));
    final leaves = (16 + 34 * g).round();
    for (var i = 0; i < leaves; i++) {
      final a = i * 2.4;
      final q = math.sqrt(i / leaves);
      _drawLeaf(
        x + math.cos(a) * q * r * 1.06,
        y + math.sin(a) * q * r * 0.92,
        6 + 6 * g,
        a + 0.4,
        i % 3 == 0 ? const Color(0xFF5AA850) : const Color(0xFF3F8A44),
        0.42,
      );
    }
    final n = g < 0.35 ? 0 : (2 + 9 * (g - 0.3) / 0.7).round();
    final curl = Paint()
      ..color = _tone(const Color(0xFF9A1C3E)).withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    for (var i = 0; i < n; i++) {
      final a = i * 2.4 + 0.7;
      final q = math.sqrt((i + 0.4) / n) * 0.8;
      final at = Offset(x + math.cos(a) * q * r, y + math.sin(a) * q * r * 0.9);
      final size = (3.4 + 2.6 * g) * (0.40 + 0.60 * o);
      _ball(at.dx, at.dy, size, const Color(0xFFE8506E));
      final spiral = Path()..moveTo(at.dx, at.dy);
      for (var k = 1; k < 22; k++) {
        final p = at + Offset.fromDirection(k * 0.42 + i, size * 0.8 * k / 22);
        spiral.lineTo(p.dx, p.dy);
      }
      _c.drawPath(spiral, curl);
    }
  }

  void _daisies(double g, double s, double o) {
    final n = g < 0.4 ? 2 : (g < 0.7 ? 4 : 6);
    for (var i = 0; i < 8; i++) {
      _drawLeaf((i - 3.5) * 1.6, 0, 15 * g + 6, -1.57 + (i - 3.5) * 0.30, _leafGreen, 0.18);
    }
    for (var i = 0; i < n; i++) {
      final f = (i - (n - 1) / 2) / n;
      final h = (60 - 30 * f.abs() - 12 * pick(i, 6)) * g;
      final bend = f * 52 * g + s * h;
      _stem(h, bend, 1.5, _leafGreen);
      final r = 5 + 5.5 * g;
      _c.save();
      _c.translate(bend, -h);
      _c.rotate(f + s);
      if (o < 0.3) {
        _bud(r * 0.42, const Color(0xFFF4F2FF));
      } else {
        _c.scale(1, 0.86);
        _ring(13, r, r * 0.19, _white, const Color(0xFFD8E0F4), i.toDouble(), o);
        _ball(0, 0, r * 0.34, const Color(0xFFFFC63A));
      }
      _c.restore();
    }
  }

  void _bells(double g, double s, double o) {
    final n = g < 0.5 ? 1 : 3;
    for (final i in const [1, 2, 0]) {
      if (i >= n) continue;
      final f = const [0.0, -1.0, 1.0][i];
      final h = (72 - 15 * f.abs()) * g;
      final bend = f * 15 * g + s * h;
      _stem(h, bend, 2.2, _leafGreen);
      _drawLeaf(0, 0, 27 * g + 5, -2.07 + f * 0.7, _leafGreen, 0.30);
      _drawLeaf(0, 0, 24 * g + 5, -1.07 + f * 0.7, _leafGreen, 0.30);
      final m = (3 + 6 * g).round();
      for (var k = m - 1; k >= 0; k--) {
        final at = _on(h, bend, 1 - k * 0.085);
        final r = (1.6 + 3.6 * g) * (0.35 + 0.65 * k / m) * (0.45 + 0.55 * o) + 1;
        _c.save();
        _c.translate(at.dx, at.dy);
        _c.rotate(k.isOdd ? -0.75 : 0.75);
        _c.drawPath(
          Path()
            ..moveTo(-r * 0.35, 0)
            ..cubicTo(-r * 0.9, r * 0.5, -r * 0.7, r * 1.5, -r * 1.05, r * 2)
            ..quadraticBezierTo(0, r * 2.45, r * 1.05, r * 2)
            ..cubicTo(r * 0.7, r * 1.5, r * 0.9, r * 0.5, r * 0.35, 0),
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(-r, 0),
              Offset(r, 0),
              [_tone(const Color(0xFF8EB4FF)), _tone(const Color(0xFF4A62D0))],
            ),
        );
        _c.drawOval(
          Rect.fromCenter(center: Offset(0, r * 2.02), width: r * 1.5, height: r * 0.52),
          Paint()..color = _tone(const Color(0xFFE4EEFF)).withValues(alpha: 0.8),
        );
        _c.restore();
      }
    }
  }

  /// Light and dark colour of the blossoms of trees and pineapples, by kind. As in Kotlin GardenArt.
  static const _blossoms = [
    (Color(0xFFFFD6E6), Color(0xFFF07AA8)),
    (Color(0xFFFFFFFF), Color(0xFFE6D2F0)),
    (Color(0xFFFFE9A8), Color(0xFFF2A63A)),
    (Color(0xFFFFD2BC), Color(0xFFF0784E)),
    (Color(0xFFE6D8FF), Color(0xFF9A78E0)),
    (Color(0xFFFFC8C8), Color(0xFFE0506A)),
  ];

  /// Two strokes: bark, and the side of it in the light.
  void _branch(Offset from, Offset to, double wide) {
    const bark = Color(0xFF8A5E40);
    for (final (k, dx, color) in [
      (1.0, 0.0, mixColor(bark, const Color(0xFF1A0A10), 0.35)),
      (0.45, -0.2 * wide, mixColor(bark, const Color(0xFFFFE0B0), 0.30)),
    ]) {
      _c.drawPath(
        Path()
          ..moveTo(from.dx + dx, from.dy)
          ..quadraticBezierTo((from.dx + to.dx) / 2 + 1.5 + dx, (from.dy + to.dy) / 2, to.dx + dx, to.dy),
        Paint()
          ..color = _tone(color)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = wide * k,
      );
    }
  }

  /// A sapling, then a trunk with a crown; [o] of today is done: buds from half of it on, all in
  /// blossom at the end.
  void _tree(Plant p, double s, double o) {
    final g = p.size;
    final h = 3 + 49 * (1 - math.exp(-2.8 * g));
    final lean = s * h * 0.6;
    if (g < 0.24) {
      _branch(const Offset(0, 1), Offset(lean, -h * 0.86), 1.2 + 4 * g);
      for (final (t, a) in const [(0.5, -0.5), (0.62, -2.6), (0.86, -0.9), (0.9, -2.2)]) {
        _drawLeaf(lean * t, -h * t, 4 + 26 * g, a + s, _leafGreen, 0.42);
      }
      return;
    }
    final r = 8 + 16 * math.pow((g - 0.24) / 0.76, 0.6).toDouble();
    final wide = 1.6 + 5.2 * g;
    _branch(const Offset(0, 1), Offset(lean, -h * 0.86), wide);
    _branch(Offset(lean * 0.25, -h * 0.45), Offset(lean - r * 0.6, -h * 0.82), wide * 0.5);
    _branch(Offset(lean * 0.35, -h * 0.55), Offset(lean + r * 0.62, -h * 0.9), wide * 0.45);

    // The crown is painted once into a picture: only its place moves with the wind.
    final (tip, root) = _blossoms[p.kind];
    final half = r * 1.2 + 9;
    final sharp = _scale * 3;
    final key = ((r * 5).round(), (o * 40).round(), _tone(_leafGreen), _tone(root), sharp);
    if (p._crownKey != key) {
      final recorder = ui.PictureRecorder();
      final page = _c;
      _c = Canvas(recorder)
        ..scale(sharp)
        ..translate(half, half);
      _paintCrown(r, o, tip, root);
      _c = page;
      final picture = recorder.endRecording();
      final px = (half * 2 * sharp).ceil();
      p._crown?.dispose();
      p._crown = picture.toImageSync(px, px);
      p._crownKey = key;
      picture.dispose();
    }
    final crown = p._crown!;
    _c.save();
    _c.translate(lean, -h - r * 0.12);
    _c.rotate(s * 0.6);
    _c.drawImageRect(
      crown,
      Rect.fromLTWH(0, 0, crown.width.toDouble(), crown.height.toDouble()),
      Rect.fromLTWH(-half, -half, crown.width / sharp, crown.height / sharp),
      Paint()..filterQuality = FilterQuality.medium,
    );
    _c.restore();

    if (o > 0.95) {
      final fallen = Paint()..color = _tone(mixColor(tip, root, 0.25)).withValues(alpha: (o - 0.95) * 20);
      for (final at in const [Offset(-19, 2), Offset(15, 5), Offset(22, 3)]) {
        _c.drawOval(Rect.fromCenter(center: at, width: 4.4, height: 2.4), fallen);
      }
    }
  }

  /// x, y and radius of the parts of a crown, in crowns.
  static const _puffs = [
    (-0.55, 0.10, 0.52),
    (0.55, 0.05, 0.52),
    (-0.30, -0.42, 0.50),
    (0.34, -0.45, 0.48),
    (0.0, -0.05, 0.62),
    (0.0, -0.75, 0.40),
  ];

  void _paintCrown(double r, double o, Color tip, Color root) {
    for (final (x, y, k) in _puffs) {
      _ball(x * r, y * r, k * r, const Color(0xFF3F8A44));
    }
    for (final (j, (x, y, k)) in _puffs.indexed) {
      final n = (k * r * 1.3).round();
      for (var i = 0; i < n; i++) {
        final q = math.sqrt((i + 0.5) / n) * k * r * 0.98;
        final at = Offset(x * r, y * r) + Offset.fromDirection(i * 2.4 + j, q);
        _drawLeaf(at.dx, at.dy, 4 + r * 0.08, i * 2.4 + j + 0.5, i % 3 == 0 ? const Color(0xFF8ACB5C) : const Color(0xFF56A048), 0.42);
      }
    }
    final all = 8 + r;
    final n = (all * ((o - 0.4) / 0.6).clamp(0.0, 1.0)).round();
    final bloom = ((o - 0.72) / 0.28).clamp(0.0, 1.0);
    for (var i = 0; i < n; i++) {
      final at = Offset.fromDirection(i * 2.4 + 0.6, math.sqrt((i + 0.5) / n) * r * 1.02);
      final y = at.dy * 0.92 - r * 0.25;
      if (bloom < 0.1) {
        _ball(at.dx, y, 1.7, root);
        continue;
      }
      _c.save();
      _c.translate(at.dx, y);
      _c.scale((0.36 + r * 0.011) * (0.4 + 0.6 * bloom));
      _ring(5, 8.5, 4.4, tip, root, i.toDouble(), 1);
      _ball(0, 0, 1.9, const Color(0xFFFFD050));
      _c.restore();
    }
  }

  /// [stops] at 0, 1/4, 1/2, 3/4 and all of today.
  static double _along(List<double> stops, double t) {
    final x = t.clamp(0.0, 1.0) * 4;
    final i = math.min(3, x.floor());
    return stops[i] + (stops[i + 1] - stops[i]) * (x - i);
  }

  /// Asleep in the earth in the morning. The ticks of today ([o]) wake it up and bring it out; when
  /// all is done it laughs, with a flower on its head.
  void _pineapple(Plant p, double s, double o, double now) {
    final k = 1 + 0.30 * ((p.size - 0.62) / 0.38).clamp(0.0, 1.0);
    final w = 15 * k;
    final h = 17 * k;
    final awake = o >= 0.36;
    final happy = o >= 0.97;
    final (tip, root) = _blossoms[p.kind];
    final rise = _along(const [0.34, 0.64, 0.78, 0.92, 1], o);
    _c.save();
    _c.clipRect(const Rect.fromLTRB(-60, -140, 60, 1.5));
    _c.translate(0, -h * rise + 3 + (1 - rise) * h * 0.55);
    _c.rotate(awake ? s * 0.7 : 0);
    final breath = 1 + (awake ? 0.012 : 0.022) * math.sin(now * (awake ? 2.4 : 1.3) + index);
    _c.scale(2 - breath, breath);

    // Its hair: a crown of leaves, a bud, then a flower.
    final top = -h + 1.5;
    final long = _along(const [6, 10, 13, 16, 19], o) * k;
    for (final (a, l) in const [(-2.75, 1.0), (-0.39, 1.0), (-2.15, 1.05), (-1.0, 1.05), (-1.57, 0.95)]) {
      _drawLeaf(0, top + 1, long * l, a + s, const Color(0xFF5FB04E), 0.38);
    }
    final bud = ((o - 0.55) / 0.2).clamp(0.0, 1.0);
    if (bud > 0) {
      final flower = ((o - 0.82) / 0.18).clamp(0.0, 1.0);
      _c.save();
      _c.translate(0, top - 1);
      _stem(12 * bud, s * 12, 2.4, _leafGreen);
      _c.translate(s * 12, -14 * bud * math.sqrt(k));
      if (flower < 0.05) {
        _bud(5 * bud, root);
      } else {
        _c.scale(0.4 + 0.6 * flower);
        _ring(8, 13 * k, 5 * k, tip, root, 0.2, 1);
        _ring(8, 8.5 * k, 3.6 * k, mixColor(tip, _white, 0.4), mixColor(root, _white, 0.25), 0.6, 1);
        _ball(0, 0, 3.6 * k, const Color(0xFFFFD050));
      }
      _c.restore();
    }
    // Two more behind the ears after about ten days in a row.
    final more = ((p.size - 0.76) / 0.05).clamp(0.0, 1.0) * ((o - 0.82) / 0.18).clamp(0.0, 1.0);
    if (more > 0.02) {
      for (final side in const [-1.0, 1.0]) {
        _c.save();
        _c.translate(side * w * 0.93, top + 3);
        _c.scale(more);
        _ring(6, 7.5, 3.2, const Color(0xFFFFE08A), const Color(0xFFF0A030), side, 1);
        _ball(0, 0, 2.2, const Color(0xFFC8641A));
        _c.restore();
      }
    }
    // Arms, up in the air when it laughs.
    final arms = ((o - 0.5) / 0.25).clamp(0.0, 1.0);
    if (arms > 0) {
      final up = happy ? 0.75 + 0.18 * math.sin(now * 5 + index) : -0.15;
      _drawLeaf(w * 0.9, h * 0.1, 11 * k * arms, -up, const Color(0xFF5FB04E), 0.4);
      _drawLeaf(-w * 0.9, h * 0.1, 11 * k * arms, math.pi + up, const Color(0xFF5FB04E), 0.4);
    }

    final body = Path()
      ..moveTo(0, -h)
      ..cubicTo(w * 0.85, -h, w * 1.12, -h * 0.1, w, h * 0.35)
      ..cubicTo(w * 0.86, h * 0.95, -w * 0.86, h * 0.95, -w, h * 0.35)
      ..cubicTo(-w * 1.12, -h * 0.1, -w * 0.85, -h, 0, -h)
      ..close();
    _c.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(-w * 0.4, -h * 0.55),
          h * 2.1,
          [
            _tone(const Color(0xFFD8FAC0)),
            _tone(const Color(0xFFA6E38E)),
            _tone(const Color(0xFF6DBB62)),
            _tone(const Color(0xFF3F8A4C)),
          ],
          const [0, 0.35, 0.75, 1],
        ),
    );
    // The skin of a pineapple, faint.
    _c.save();
    _c.clipPath(body);
    final skin = Paint()
      ..color = _tone(const Color(0xFF3F8A4C)).withValues(alpha: 0.24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    for (var i = -4; i <= 4; i++) {
      final x = i * w * 0.5;
      _c.drawLine(Offset(x - h, h), Offset(x + h, -h), skin);
      _c.drawLine(Offset(x + h, h), Offset(x - h, -h), skin);
    }
    _c.restore();
    _face(w, h, k, o, awake: awake, happy: happy, blink: (now + index * 1.3) % 4.6 < 0.14);
    _c.restore();

    // Earth in front of its feet.
    Color earth(Color c) => mixColor(c, const Color(0xFF0E1838), (1 - _l.day) * (1 - _l.glow * 0.6) * 0.30);
    _c.drawPath(
      Path()
        ..moveTo(-19, 3)
        ..quadraticBezierTo(-12, -3.4, -3, -1.6)
        ..quadraticBezierTo(6, -4, 19, 3)
        ..quadraticBezierTo(0, 8, -19, 3),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, -4),
          const Offset(0, 5),
          [earth(const Color(0xFF7A543C)), earth(const Color(0xFF523628))],
        ),
    );
    if (!awake) {
      // A small z on its way up.
      final t = (now * 0.35 + index * 0.4) % 1;
      final z = Offset(15 + 5 * t, -20 - 14 * t);
      final l = 2.2 + 1.6 * t;
      _c.drawPath(
        Path()
          ..moveTo(z.dx - l, z.dy - l)
          ..lineTo(z.dx + l, z.dy - l)
          ..lineTo(z.dx - l, z.dy + l)
          ..lineTo(z.dx + l, z.dy + l),
        Paint()
          ..color = (_l.day > 0.5 ? const Color(0xFF1C3F21) : const Color(0xFFE6F0EB)).withValues(alpha: 0.8 * math.sin(math.pi * t))
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 1.2,
      );
    }
  }

  void _face(double w, double h, double k, double o, {required bool awake, required bool happy, required bool blink}) {
    const ink = Color(0xFF1D2A1E);
    final fill = Paint()..color = ink;
    final line = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.7 * k;
    final cheek = Paint()..color = const Color(0xFFFF8296).withValues(alpha: 0.2 + 0.24 * math.min(1.0, o * 2));
    final y = -h * 0.14;
    void curve(Offset at, double r, double from, double sweep) =>
        _c.drawArc(Rect.fromCircle(center: at, radius: r), from, sweep, false, line);
    for (final side in const [-1.0, 1.0]) {
      _c.drawOval(Rect.fromCenter(center: Offset(side * w * 0.62, h * 0.12), width: 6.4 * k, height: 4 * k), cheek);
      final at = Offset(side * w * 0.38, y);
      if (happy) {
        curve(at + const Offset(0, 1.6), 2.9 * k, math.pi + 0.3, math.pi - 0.6);
      } else if (!awake || blink) {
        curve(at - const Offset(0, 1), 2.6 * k, 0.35, math.pi - 0.7);
      } else {
        final wide = o < 0.6 ? 1.7 : 2.4; // still a little sleepy
        _c.drawOval(Rect.fromCenter(center: at, width: 3.8 * k, height: 2 * wide * k), fill);
        _c.drawCircle(at - const Offset(0.6, 0.9), 0.7, Paint()..color = _white);
      }
    }
    line.strokeWidth = 1.5 * k;
    if (happy) {
      _c.drawPath(
        Path()
          ..moveTo(-3.6 * k, h * 0.13)
          ..quadraticBezierTo(0, h * 0.17, 3.6 * k, h * 0.13)
          ..quadraticBezierTo(3 * k, h * 0.44, 0, h * 0.44)
          ..quadraticBezierTo(-3 * k, h * 0.44, -3.6 * k, h * 0.13),
        Paint()..color = const Color(0xFF5A1E2C),
      );
      _c.drawOval(Rect.fromCenter(center: Offset(0, h * 0.37), width: 3.8 * k, height: 2.2 * k), Paint()..color = const Color(0xFFF58AA0));
    } else if (awake) {
      curve(Offset(0, h * 0.10), o < 0.6 ? 2 : 3.2, 0.4, math.pi - 0.8);
    } else {
      _c.drawCircle(Offset(0, h * 0.16), 1.3, line);
    }
  }

  /// A glass bell [h] high, half [w] across, over a paused habit.
  void _bell(double h, double w, double there) {
    final glass = Path()
      ..moveTo(-w, 3)
      ..lineTo(-w, -h + w)
      ..arcTo(Rect.fromCircle(center: Offset(0, -h + w), radius: w), math.pi, math.pi, false)
      ..lineTo(w, 3)
      ..quadraticBezierTo(0, 9, -w, 3);
    Color shine(double a) => const Color(0xFFD2E6FF).withValues(alpha: a * there);
    // Set down from above.
    _c.save();
    _c.translate(0, -30 * (1 - there));
    _c.drawPath(
      glass,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(-w, 0),
          Offset(w, 0),
          [shine(0.34), shine(0.08), shine(0.12), shine(0.36)],
          const [0, 0.3, 0.8, 1],
        ),
    );
    final line = Paint()
      ..color = shine(0.8)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.1;
    _c.drawPath(glass, line);
    _c.drawArc(
      Rect.fromCircle(center: Offset(0, -h + w), radius: w - 5.5),
      math.pi * 1.08,
      math.pi * 0.34,
      false,
      Paint()
        ..color = _white.withValues(alpha: 0.75 * there)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.6,
    );
    _c.drawCircle(Offset(0, -h - 2.5), 3.2, Paint()..color = shine(0.95));
    _c.restore();
  }

  /// A butterfly by day when the habit is done, fireflies at night.
  void _visitors(Size size, PlantSpot spot, double now) {
    final day = _l.day * (1 - _l.glow);
    if (day > 0.5 && plant.done && plant.sleep == 0) {
      final t = now * 0.27 + index * 2.6;
      final at = Offset(
        spot.wide * (0.52 + 0.40 * math.sin(t * 1.3 + index)),
        size.height * (0.34 + 0.20 * math.sin(t * 2.1 + index * 1.7)) + 5 * math.sin(now * 3 + index),
      );
      final flap = 0.25 + 0.75 * math.sin(now * 9 + index * 2).abs();
      final wing = Paint()..color = index.isEven ? const Color(0xFFFFA43C) : const Color(0xFF9CC8FF);
      _c.save();
      _c.translate(at.dx, at.dy);
      _c.rotate(0.4 * math.cos(t * 1.3 + index));
      for (final side in const [-1.0, 1.0]) {
        _c.drawOval(Rect.fromCenter(center: Offset(side * 3.4 * flap, -2), width: 6.4 * flap, height: 7.4), wing);
        _c.drawOval(Rect.fromCenter(center: Offset(side * 2.6 * flap, 3), width: 4.6 * flap, height: 5), wing);
      }
      _c.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 1.5, height: 8),
        Paint()..color = const Color(0xFF2A1C18),
      );
      _c.restore();
    }
    if (_l.day < 0.4) {
      for (var i = 0; i < 3; i++) {
        final k = index * 3 + i;
        final on = math.pow(math.max(0.0, math.sin(now * 0.9 + k * 2.1)), 3).toDouble() * (1 - _l.day * 2.5);
        if (on < 0.02) continue;
        final at = Offset(
          size.width * (0.06 + 0.88 * scatter(k, 31)) + 18 * math.sin(now * 0.31 + k * 1.7),
          size.height * (0.12 + 0.76 * scatter(k, 32)) + 8 * math.sin(now * 0.47 + k * 2.3),
        );
        paintGlow(_c, at, 9, const Color(0xFFE6FF8A), 0.45 * on);
        _c.drawCircle(at, 1.2, Paint()..color = const Color(0xFFF6FFD0).withValues(alpha: math.min(1.0, on)));
      }
    }
  }
}
