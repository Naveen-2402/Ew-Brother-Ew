import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../../domain/models.dart';
import '../../core/habit_icons.dart';
import '../../core/theme.dart';
import '../play/game_scene.dart';
import '../today/sky_scene.dart';

/// The garden above the habit list: every habit is a plant that grows with its streak. It opens
/// up and gets watered when the habit is done today, and sleeps under a glass bell while the
/// habit is paused. The wooden tag in front has the habit's icon and its streak.

/// How big a plant is (0 to 1) after a [streak] of days: fast in the first weeks, full after about 60.
double plantSize(int streak) => streak <= 0 ? 0 : 0.10 + 0.90 * (1 - math.exp(-streak / 14));

/// Where the plants stand, in px.
class GardenLayout {
  /// [sky]: height down to the fence.
  GardenLayout({required this.width, required this.sky, required int count}) : count = math.max(1, count) {
    rows = this.count <= 5 ? 1 : (this.count <= 14 ? 2 : (this.count / 7).ceil());
    perRow = (this.count / rows).ceil();
    scale = (width / perRow / 78).clamp(0.62, 1.25);
  }

  final double width;
  final double sky;

  /// Beds: at least one, also without habits.
  final int count;
  late final int rows;
  late final int perRow;

  /// Size of the plants.
  late final double scale;

  /// From one row to the next: a plant and the tag of the one behind it.
  double get _gap => 100 * scale + 26;
  double get height => sky + 98 * scale + (rows - 1) * _gap + 52;

  /// The foot of plant [i].
  Offset at(int i) {
    final row = i ~/ perRow;
    final inRow = math.min(perRow, count - row * perRow);
    final k = i - row * perRow;
    return Offset(width * (k + 0.5) / inRow, sky + 98 * scale + row * _gap + (k.isOdd ? 6 * scale : 0));
  }

  /// Where a tap opens plant [i].
  Rect plot(int i) {
    final foot = at(i);
    final wide = math.min(width / perRow, 90 * scale);
    return Rect.fromLTRB(foot.dx - wide / 2, foot.dy - 86 * scale, foot.dx + wide / 2, foot.dy + 24);
  }
}

class Plant {
  Plant(this.id);

  final int id;

  /// 0 sunflower, 1 lavender, 2 tulips, 3 roses, 4 daisies, 5 bellflower. A habit keeps its plant.
  int get kind => id % 6;

  /// All 0 to 1: how big, how far its flowers are open, how fast asleep.
  double size = 0;
  double open = 0;
  double sleep = 0;

  double _size = 0;
  double _open = 0;
  double _sleep = 0;

  bool done = false;

  /// Seconds since it was watered.
  double watered = 9;
}

/// The plants on their way to what the habits say.
class GardenStage {
  final _plants = <int, Plant>{};
  List<Plant> plants = const [];

  void set(List<HabitStatus> habits, String today) {
    plants = [
      for (final h in habits)
        (_plants.putIfAbsent(h.habit.id, () => Plant(h.habit.id)))
          .._size = plantSize(h.streak)
          .._open = h.doneToday ? 1 : (h.dueToday ? 0.4 : 0.7)
          .._sleep = h.habit.pausedOn(today) == null ? 0 : 1,
    ];
    for (final (i, h) in habits.indexed) {
      final p = plants[i];
      if (h.doneToday && !p.done && p.size > 0) p.watered = 0;
      p.done = h.doneToday;
    }
    _plants.removeWhere((id, _) => habits.every((h) => h.habit.id != id));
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

/// The garden under its sky, with [child] (the title) on it. A tap on a plant calls [onPlant].
class HabitGarden extends StatefulWidget {
  const HabitGarden({
    super.key,
    required this.habits,
    required this.today,
    required this.page,
    required this.onPlant,
    required this.child,
  });

  final List<HabitStatus> habits;
  final String today;

  /// The page's own colour, which the grass runs out into.
  final Color page;
  final void Function(HabitStatus habit) onPlant;
  final Widget child;

  @override
  State<HabitGarden> createState() => _HabitGardenState();
}

class _HabitGardenState extends State<HabitGarden> {
  final _stage = GardenStage();

  @override
  void initState() {
    super.initState();
    _stage.set(widget.habits, widget.today);
  }

  @override
  void didUpdateWidget(HabitGarden old) {
    super.didUpdateWidget(old);
    _stage.set(widget.habits, widget.today);
  }

  @override
  Widget build(BuildContext context) {
    final habits = widget.habits;
    final text = MediaQuery.textScalerOf(context).scale(100) / 100;
    final sky = MediaQuery.paddingOf(context).top + 84 + 24 * math.max(1.0, text);
    return LayoutBuilder(
      builder: (context, box) {
        final l = GardenLayout(width: box.maxWidth, sky: sky, count: habits.length);
        return SizedBox(
          height: l.height,
          child: Stack(
            children: [
              Positioned.fill(
                child: SkyScene(
                  land: l.height - sky,
                  step: _stage.step,
                  front: (light, frame, time) => Stack(
                    fit: StackFit.expand,
                    children: [
                      RepaintBoundary(
                        child: CustomPaint(
                          painter: GardenGroundPainter(
                            layout: l,
                            light: light,
                            page: widget.page,
                            tags: [for (final h in habits) (habitIcon(h.habit.icon), h.streak)],
                          ),
                        ),
                      ),
                      RepaintBoundary(
                        child: CustomPaint(
                          painter: PlantsPainter(
                            layout: l,
                            plants: _stage.plants,
                            light: light,
                            time: time,
                            repaint: Listenable.merge([frame, light]),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // The rows below say the same to a screen reader, and open the same page.
              for (final (i, h) in habits.indexed)
                Positioned.fromRect(
                  rect: l.plot(i),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: () => widget.onPlant(h),
                  ),
                ),
              Positioned(left: 0, right: 0, top: MediaQuery.paddingOf(context).top, child: widget.child),
            ],
          ),
        );
      },
    );
  }
}

/// Hills, the fence, grass, the beds and their tags. Painted again when the light changes.
class GardenGroundPainter extends CustomPainter {
  GardenGroundPainter({required this.layout, required this.light, required this.page, required this.tags})
      : super(repaint: light);

  final GardenLayout layout;
  final ValueListenable<SkyLight> light;
  final Color page;

  /// Icon and streak per plant.
  final List<(IconData, int)> tags;

  @override
  void paint(Canvas canvas, Size size) {
    final l = light.value;
    final w = size.width;
    final hz = layout.sky;
    Paint down(double from, double to, List<Color> colors, [List<double>? stops]) =>
        Paint()..shader = ui.Gradient.linear(Offset(0, from), Offset(0, to), colors, stops);

    canvas.drawPath(
      hills(size, hz + 2, 30, 75, 0.4),
      down(hz - 30, hz, [
        l.tint(const Color(0xFF2C3260), const Color(0xFF8A4E6E), const Color(0xFF6FA3B4)),
        l.tint(const Color(0xFF2A3560), const Color(0xFF9A5C64), const Color(0xFF8FBCB4)),
      ]),
    );
    canvas.drawPath(
      hills(size, hz + 10, 18, 52, 2.2),
      Paint()..color = l.tint(const Color(0xFF1A2A48), const Color(0xFF573A54), const Color(0xFF4E8A6A)),
    );
    canvas.drawRect(
      Rect.fromLTRB(0, hz + 4, w, size.height),
      down(
        hz + 4,
        size.height,
        [
          l.tint(const Color(0xFF1E3A48), const Color(0xFF6E7A4C), const Color(0xFF6CA858)),
          l.tint(const Color(0xFF16303A), const Color(0xFF4A5A3E), const Color(0xFF4E8C48)),
          page,
        ],
        const [0, 0.78, 1],
      ),
    );
    _fence(canvas, l, w, hz + 10);
    paintGrass(canvas, l, w, hz + 18, size.height - 30, (w * (size.height - hz) / 420).round());
    // Small flowers between the blades.
    for (var i = 0; i < w / 9; i++) {
      final at = Offset(pick(i, 21) * w, hz + 22 + pick(i, 22) * (size.height - hz - 62));
      final petal = l.tint(const Color(0xFF8E9CD0), const Color(0xFFF0C0A0), i.isEven ? const Color(0xFFFFFFFF) : const Color(0xFFFFE27A));
      for (var k = 0; k < 5; k++) {
        canvas.drawCircle(at + Offset.fromDirection(k * 1.257, 1.5), 1.1, Paint()..color = petal);
      }
      canvas.drawCircle(at, 0.9, Paint()..color = const Color(0xFFE0A030));
    }
    for (var i = 0; i < layout.count; i++) {
      _bed(canvas, l, i);
    }
    for (final (i, (icon, streak)) in tags.indexed) {
      _tag(canvas, layout.at(i) + Offset(0, 13 * math.min(1.0, layout.scale)), icon, streak);
    }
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

  /// A mound of earth with a few stones in it.
  void _bed(Canvas canvas, SkyLight l, int i) {
    Color earth(Color c) => mixColor(c, const Color(0xFF0E1838), (1 - l.day) * (1 - l.glow * 0.6) * 0.30);
    canvas.save();
    final at = layout.at(i);
    canvas.translate(at.dx, at.dy);
    canvas.scale(layout.scale);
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
        Offset((pick(k + i * 5, 40) - 0.5) * 42, -3.4 + 4 * pick(k + i * 5, 41)),
        0.8 + 0.9 * pick(k, 42),
        Paint()..color = earth(k.isOdd ? const Color(0xFFA87E5E) : const Color(0xFF3A241A)).withValues(alpha: 0.7),
      );
    }
    canvas.restore();
  }

  void _tag(Canvas canvas, Offset at, IconData icon, int streak) {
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
  bool shouldRepaint(GardenGroundPainter old) => true; // only built again when the habits change
}

const _leafGreen = Color(0xFF4E9A48);
const _white = Color(0xFFFFFFFF);

/// The plants, swaying a little, with butterflies by day and fireflies at night.
class PlantsPainter extends CustomPainter {
  PlantsPainter({
    required this.layout,
    required this.plants,
    required this.light,
    required this.time,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final GardenLayout layout;
  final List<Plant> plants;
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

  @override
  void paint(Canvas canvas, Size size) {
    _c = canvas;
    if (_leaves.length + _petals.length + _balls.length > 160) {
      _leaves.clear();
      _petals.clear();
      _balls.clear();
    }
    _l = light.value;
    final now = time() % 1000;
    for (final (i, p) in plants.indexed) {
      if (i >= layout.count) break;
      final at = layout.at(i);
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.scale(layout.scale);
      canvas.translate(0, -4);
      _plant(p, (0.02 + 0.05 * math.sin(now * 1.1 + i * 1.9)) * (1 - p.sleep), now);
      canvas.restore();
    }
    _visitors(size, now);
  }

  @override
  bool shouldRepaint(PlantsPainter old) => true;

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
    final open = p.open * (1 - 0.8 * p.sleep);
    if (g < 0.03) {
      _drawLeaf(0, -1, 7, -2.3, _leafGreen, 0.42);
      _drawLeaf(0, -1, 7, -0.85, _leafGreen, 0.42);
    } else if (g < 0.24) {
      _sprout(g, sway);
    } else {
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
    if (p.sleep > 0.01) _bell(math.max(34.0, 82 * g + 12), p.sleep);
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
    if (g < 0.42) {
      _bud(5 + 6 * g, const Color(0xFFF2B024));
    } else {
      final r = 11 + 10 * g;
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
        final r = (1.1 + 2.0 * g) * (0.55 + 0.45 * o) * (1 - 0.5 * (k / m - 0.55).abs());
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
      final size = (3.4 + 2.6 * g) * (0.62 + 0.38 * o);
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
      _c.scale(1, 0.86);
      _ring(13, r, r * 0.19, _white, const Color(0xFFD8E0F4), i.toDouble(), o);
      _ball(0, 0, r * 0.34, const Color(0xFFFFC63A));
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
        final r = (1.6 + 3.6 * g) * (0.35 + 0.65 * k / m) * (0.7 + 0.3 * o) + 1;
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

  /// A glass bell [h] high over a paused habit.
  void _bell(double h, double there) {
    const w = 25.0;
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
          const Offset(-w, 0),
          const Offset(w, 0),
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

  /// Two butterflies by day, fireflies at night.
  void _visitors(Size size, double now) {
    final low = size.height - 40;
    final high = layout.sky + 20;
    final day = _l.day * (1 - _l.glow);
    if (day > 0.5 && plants.any((p) => p.done)) {
      for (var i = 0; i < 2; i++) {
        final t = now * 0.21 + i * 2.6;
        final at = Offset(
          size.width * (0.5 + 0.40 * math.sin(t * 1.3 + i)),
          high + (low - high) * (0.36 + 0.26 * math.sin(t * 2.1 + i * 1.7)) + 5 * math.sin(now * 3 + i),
        );
        final flap = 0.25 + 0.75 * math.sin(now * 9 + i * 2).abs();
        final wing = Paint()..color = i == 0 ? const Color(0xFFFFA43C) : const Color(0xFF9CC8FF);
        _c.save();
        _c.translate(at.dx, at.dy);
        _c.rotate(0.4 * math.cos(t * 1.3 + i));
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
    }
    if (_l.day < 0.4) {
      for (var i = 0; i < 9; i++) {
        final on = math.pow(math.max(0.0, math.sin(now * 0.9 + i * 2.1)), 3).toDouble() * (1 - _l.day * 2.5);
        if (on < 0.02) continue;
        final at = Offset(
          size.width * (0.06 + 0.88 * pick(i, 2)) + 18 * math.sin(now * 0.31 + i * 1.7),
          high + (low - high) * pick(i, 7) + 10 * math.sin(now * 0.47 + i * 2.3),
        );
        paintGlow(_c, at, 9, const Color(0xFFE6FF8A), 0.55 * on);
        _c.drawCircle(at, 1.2, Paint()..color = const Color(0xFFF6FFD0).withValues(alpha: math.min(1.0, on)));
      }
    }
  }
}
