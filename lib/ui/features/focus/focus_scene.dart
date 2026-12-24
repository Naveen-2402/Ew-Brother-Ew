import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'scene_tools.dart';

/// The focus timer's scene, all drawn in code: a village library by a temple tank. The sky and
/// water are a GPU shader (shaders/village_sky.frag); the village is drawn on top. The moon rides
/// an arc that is also the dial. As it moves the library's windows light up; dawn is the reward,
/// and breaks are by day.

/// The moon's path across the sky. 0 = its left end, 1 = its right.
class SkyArc {
  SkyArc({required this.size, required this.horizon, required double top})
      : center = Offset(size.width / 2, horizon - size.height * 0.045) {
    radius = Size(size.width * 0.42, math.max(40, math.min(size.height * 0.40, center.dy - top - moon)));
  }

  final Size size;
  final double horizon;
  final Offset center;
  late final Size radius;

  /// Radius of the moon, as in the shader.
  double get moon => size.width * 0.066;

  static const _from = 14 * math.pi / 180;
  static const _sweep = 152 * math.pi / 180;

  Offset at(double t) {
    final a = _from + _sweep * t;
    return Offset(center.dx - radius.width * math.cos(a), center.dy - radius.height * math.sin(a));
  }

  /// Where on the arc a finger at [p] points.
  double nearest(Offset p) {
    final up = (center.dy - p.dy) / radius.height;
    final left = (center.dx - p.dx) / radius.width;
    if (up <= 0) return left > 0 ? 0 : 1;
    return ((math.atan2(up, left) - _from) / _sweep).clamp(0.0, 1.0);
  }
}

/// [at], [day] (0 night, 0.5 dawn, 1 day) and [lit] (windows, 0 to 1) glide to new values over
/// [duration]. [fromRight]: the dots light up from the right (the sun's way back in a break).
class FocusScene extends ImplicitlyAnimatedWidget {
  const FocusScene({
    super.key,
    required super.duration,
    super.curve = Curves.easeInOutCubic,
    required this.arc,
    required this.at,
    required this.day,
    required this.lit,
    this.fromRight = false,
  });

  final SkyArc arc;
  final double at;
  final double day;
  final double lit;
  final bool fromRight;

  @override
  AnimatedWidgetBaseState<FocusScene> createState() => _FocusSceneState();
}

class _FocusSceneState extends AnimatedWidgetBaseState<FocusScene> with SceneClock {
  Tween<double>? _at;
  Tween<double>? _day;
  Tween<double>? _lit;
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    loadShader('shaders/village_sky.frag').then((s) {
      if (mounted) setState(() => _shader = s);
    });
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  void forEachTween(TweenVisitor<dynamic> visitor) {
    Tween<double> make(dynamic v) => Tween<double>(begin: v as double);
    _at = visitor(_at, widget.at, make) as Tween<double>?;
    _day = visitor(_day, widget.day, make) as Tween<double>?;
    _lit = visitor(_lit, widget.lit, make) as Tween<double>?;
  }

  @override
  Widget build(BuildContext context) {
    final arc = widget.arc;
    final at = _at!.evaluate(animation);
    final day = _day!.evaluate(animation);
    final lit = _lit!.evaluate(animation);
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            painter: SkyPainter(
              shader: _shader,
              body: arc.at(at),
              moon: arc.moon,
              horizon: arc.horizon,
              day: day,
              time: clock,
            ),
          ),
        ),
        CustomPaint(painter: _DotsPainter(arc: arc, at: at, fromRight: widget.fromRight)),
        RepaintBoundary(
          child: CustomPaint(
            painter: VillagePainter(
              origin: Offset(arc.size.width / 2, arc.horizon),
              unit: math.min(arc.size.width, 520) / 360 * 1.14,
              day: day,
              lit: lit,
              reflect: true,
            ),
          ),
        ),
      ],
    );
  }
}

/// The sky and the water. Without [shader]: flat gradients and a plain moon (also the still
/// picture on Today's focus card).
class SkyPainter extends CustomPainter {
  SkyPainter({
    this.shader,
    required this.body,
    required this.moon,
    required this.horizon,
    required this.day,
    this.time,
  }) : super(repaint: time);

  final ui.FragmentShader? shader;
  final Offset body;
  final double moon;
  final double horizon;
  final double day;
  final ValueNotifier<double>? time;

  static const _top = [Color(0xFF130E22), Color(0xFF33265C), Color(0xFF174D78)];
  static const _low = [Color(0xFF41336B), Color(0xFFFBA359), Color(0xFFEDCC9C)];

  @override
  void paint(Canvas canvas, Size size) {
    final s = shader;
    if (s != null) {
      // The order of the uniforms in the shader file.
      s
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, body.dx)
        ..setFloat(3, body.dy)
        ..setFloat(4, horizon)
        ..setFloat(5, time?.value ?? 0)
        ..setFloat(6, day);
      canvas.drawRect(Offset.zero & size, Paint()..shader = s);
      return;
    }
    final top = _blend(_top, day);
    final low = _blend(_low, day);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, horizon),
      Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, horizon), [top, low]),
    );
    canvas.drawRect(
      Rect.fromLTRB(0, horizon, size.width, size.height),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, horizon), Offset(0, size.height), [
          Color.lerp(low, Colors.black, 0.5)!,
          Color.lerp(top, Colors.black, 0.4)!,
        ]),
    );
    final light = day < 0.4 ? const Color(0xFFF2ECDB) : const Color(0xFFFFE6A8);
    canvas.drawCircle(
      body,
      moon * 3.4,
      Paint()..shader = ui.Gradient.radial(body, moon * 3.4, [light.withValues(alpha: 0.32), light.withValues(alpha: 0)]),
    );
    canvas.drawCircle(body, moon, Paint()..color = light);
  }

  @override
  bool shouldRepaint(SkyPainter old) =>
      old.shader != shader || old.body != body || old.day != day || old.horizon != horizon;
}

/// One small star per 5 minutes along the arc (larger every half hour), lit where the moon has been.
class _DotsPainter extends CustomPainter {
  _DotsPainter({required this.arc, required this.at, required this.fromRight});

  final SkyArc arc;
  final double at;
  final bool fromRight;

  @override
  void paint(Canvas canvas, Size size) {
    final moon = arc.at(at);
    for (var i = 0; i < 24; i++) {
      final t = i / 23;
      final p = arc.at(t);
      final gap = (p - moon).distance - arc.moon;
      if (gap < 3) continue; // behind the moon
      final on = fromRight ? t >= at : t <= at;
      canvas.drawCircle(
        p,
        (i + 1) % 6 == 0 ? 2.8 : 1.7,
        Paint()..color = const Color(0xFFFFF1D6).withValues(alpha: on ? 0.95 : 0.34),
      );
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) => old.at != at || old.arc != arc || old.fromRight != fromRight;
}

Color _blend(List<Color> c, double day) =>
    day < 0.5 ? Color.lerp(c[0], c[1], day * 2)! : Color.lerp(c[1], c[2], day * 2 - 1)!;

/// Each colour at night, dawn and day.
class _Tones {
  _Tones(double day)
      : far = _blend(const [Color(0xFF3A2E63), Color(0xFFA8607A), Color(0xFF86A9AE)], day),
        near = _blend(const [Color(0xFF281F49), Color(0xFF74455F), Color(0xFF5C8A80)], day),
        tree = _blend(const [Color(0xFF1A1331), Color(0xFF43304A), Color(0xFF3A6350)], day),
        wall = _blend(const [Color(0xFF33274B), Color(0xFF8C6068), Color(0xFFEBD9B4)], day),
        wallLow = _blend(const [Color(0xFF2A2040), Color(0xFF7A535F), Color(0xFFDCC59B)], day),
        roof = _blend(const [Color(0xFF4A2B3C), Color(0xFF8A4142), Color(0xFFB9583A)], day),
        tile = _blend(const [Color(0xFF5F384A), Color(0xFFA65650), Color(0xFFCF7350)], day),
        wood = _blend(const [Color(0xFF170F24), Color(0xFF33202E), Color(0xFF5B3526)], day),
        ground = _blend(const [Color(0xFF130D20), Color(0xFF2B1D2C), Color(0xFF465236)], day),
        step = _blend(const [Color(0xFF241A36), Color(0xFF4C3543), Color(0xFFA79B80)], day),
        palm = _blend(const [Color(0xFF0F0A1A), Color(0xFF271A28), Color(0xFF26402F)], day),
        edge = _blend(const [Color(0xFF8E86C8), Color(0xFFFFC08A), Color(0xFFFFF1CF)], day),
        glass = _blend(const [Color(0xFF1B1430), Color(0xFF453A4C), Color(0xFF6E7F86)], day),
        dark = _blend(const [Color(0xFF1B1430), Color(0xFF33272F), Color(0xFF4B3A33)], day);

  final Color far, near, tree, wall, wallLow, roof, tile, wood, ground, step, palm, edge, glass, dark;
}

/// The village on the bank: hills, trees, the library ("nūlagam" on its board) with a tiled roof
/// and a pillared verandah, palmyra and coconut palms, and the mascot reading by a lantern.
/// [origin]: the middle of the waterline. [unit]: px per drawing unit (the scene is 380 wide).
/// [lit]: how much of the library is lit, 0 to 1 (ten lamps: seven windows, the door, the board).
class VillagePainter extends CustomPainter {
  VillagePainter({
    required this.origin,
    required this.unit,
    required this.day,
    required this.lit,
    this.reflect = false,
  });

  final Offset origin;
  final double unit;
  final double day;
  final double lit;
  final bool reflect;

  static const _lamp = Color(0xFFFFB547);

  @override
  void paint(Canvas canvas, Size size) {
    if (reflect) {
      final water = Rect.fromLTRB(0, origin.dy + 3 * unit, size.width, size.height);
      canvas.save();
      canvas.clipRect(water);
      canvas.saveLayer(water, Paint()..color = const Color(0x6BFFFFFF));
      canvas.translate(origin.dx, origin.dy);
      canvas.scale(unit, -0.55 * unit);
      _draw(canvas, size);
      canvas.restore();
      canvas.restore();
    }
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(unit);
    _draw(canvas, size);
    canvas.restore();
  }

  void _draw(Canvas canvas, Size size) {
    final c = _Tones(day);
    // Half the width the hills and the bank must cover, in units.
    final reach = math.max(190.0, math.max(origin.dx, size.width - origin.dx) / unit + 4);
    _land(canvas, c, reach);
    _library(canvas, c);
    _bank(canvas, c, reach);
    _palmyra(canvas, c.palm, -116, 92, 1.05);
    _palmyra(canvas, c.palm, -142, 72, 0.85);
    _coconut(canvas, c.palm);
    _reader(canvas, c);
  }

  static Paint _fill(Color c) => Paint()..color = c;

  static Paint _pen(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round;

  static void _box(Canvas canvas, double x, double y, double w, double h, Color c) =>
      canvas.drawRect(Rect.fromLTWH(x, y, w, h), _fill(c));

  static void _shape(Canvas canvas, List<Offset> points, Color c) =>
      canvas.drawPath(Path()..addPolygon(points, true), _fill(c));

  static void _line(Canvas canvas, double x1, double y1, double x2, double y2, Color c, double w) =>
      canvas.drawLine(Offset(x1, y1), Offset(x2, y2), _pen(c, w));

  /// Lamplight around [at].
  static void _glow(Canvas canvas, Offset at, double r, double alpha) => canvas.drawCircle(
        at,
        r,
        Paint()..shader = ui.Gradient.radial(at, r, [_lamp.withValues(alpha: alpha), _lamp.withValues(alpha: 0)]),
      );

  void _land(Canvas canvas, _Tones c, double reach) {
    canvas.drawPath(
      Path()
        ..moveTo(-reach, 0)
        ..lineTo(-reach, -30)
        ..lineTo(-190, -30)
        ..cubicTo(-160, -34, -140, -62, -112, -60)
        ..cubicTo(-84, -58, -70, -30, -34, -30)
        ..cubicTo(4, -30, 30, -44, 60, -42)
        ..cubicTo(92, -40, 112, -74, 146, -72)
        ..cubicTo(168, -70, 180, -52, 190, -48)
        ..lineTo(reach, -48)
        ..lineTo(reach, 0)
        ..close(),
      _fill(c.far),
    );
    canvas.drawPath(
      Path()
        ..moveTo(-reach, 0)
        ..lineTo(-reach, -18)
        ..lineTo(-190, -18)
        ..cubicTo(-150, -20, -120, -34, -84, -30)
        ..cubicTo(-40, -26, -20, -16, 20, -18)
        ..cubicTo(70, -20, 96, -38, 130, -34)
        ..cubicTo(156, -31, 176, -24, 190, -26)
        ..lineTo(reach, -26)
        ..lineTo(reach, 0)
        ..close(),
      _fill(c.near),
    );
    final n = (reach * 2 / 12.8).ceil();
    for (var i = 0; i <= n; i++) {
      final r = 7 + (i * 7 % 5) * 1.5;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(-reach + i * 12.8, -9.0 - (i * 5 % 4)), width: r * 2.3, height: r * 2),
        _fill(c.tree),
      );
    }
  }

  /// How far the [k]th of ten lamps is on.
  double _on(int k) => (lit * 10 - k).clamp(0.0, 1.0);

  void _window(Canvas canvas, _Tones c, double x, double y, double w, double h, int k) {
    final on = _on(k);
    if (on > 0) _glow(canvas, Offset(x + w / 2, y + h / 2), w * 2.6, 0.42 * on * (1 - 0.6 * day));
    _box(canvas, x - 1, y - 1, w + 2, h + 2, c.wood);
    _box(canvas, x, y, w, h, Color.lerp(c.glass, const Color(0xFFFFC873), on)!);
    _line(canvas, x + w / 2, y, x + w / 2, y + h, c.wood, 0.9);
    _line(canvas, x, y + h * 0.42, x + w, y + h * 0.42, c.wood, 0.9);
  }

  void _library(Canvas canvas, _Tones c) {
    // Upper floor and its roof.
    _box(canvas, -36, -72, 72, 26, c.wall);
    _shape(canvas, const [Offset(-46, -68), Offset(-24, -93), Offset(24, -93), Offset(46, -68)], c.roof);
    for (var i = 1; i < 5; i++) {
      final f = i / 5;
      _line(canvas, -46 + 22 * f, -68 - 25 * f, 46 - 22 * f, -68 - 25 * f, c.tile, 0.7);
    }
    for (var i = -5; i <= 5; i++) {
      _line(canvas, i * 8.2, -68.5, i * 4.5, -92.5, c.tile, 0.45);
    }
    _line(canvas, -25, -93.4, 25, -93.4, c.edge, 1.1);
    _line(canvas, -46, -68, 46, -68, c.wood, 1.4);
    _shape(canvas, const [Offset(-1.6, -93), Offset(0, -101), Offset(1.6, -93)], c.edge);
    _window(canvas, c, -27, -64, 11, 13, 7);
    _window(canvas, c, -5.5, -64, 11, 13, 8);
    _window(canvas, c, 16, -64, 11, 13, 9);

    // Ground floor: two windows each side of the door, and shelves of books behind it.
    _box(canvas, -58, -40, 116, 30, c.wallLow);
    _window(canvas, c, -52, -33, 10, 15, 0);
    _window(canvas, c, 42, -33, 10, 15, 1);
    _window(canvas, c, -32, -33, 10, 15, 2);
    _window(canvas, c, 22, -33, 10, 15, 3);
    final door = _on(4);
    _box(canvas, -9, -35, 18, 25, c.wood);
    _box(canvas, -7, -33, 14, 23, Color.lerp(c.dark, const Color(0xFFFFD899), door)!);
    if (door > 0) {
      const spines = [Color(0xFFC2446F), Color(0xFF3E8E3A), Color(0xFF2E78C2), Color(0xFF8A4142)];
      for (var i = 0; i < 4; i++) {
        _box(canvas, -7, -31 + i * 5.4, 14, 0.9, c.wood);
        for (var j = 0; j < 6; j++) {
          final short = (i + j) % 3 * 0.5;
          _box(canvas, -6.4 + j * 2.25, -30.2 + i * 5.4 + short, 1.5, 4.2 - short,
              spines[(i * 3 + j) % 4].withValues(alpha: door));
        }
      }
    }

    // The verandah: a second tiled roof on six pillars.
    _shape(canvas, const [Offset(-70, -37), Offset(-54, -50), Offset(54, -50), Offset(70, -37)], c.roof);
    for (var i = 1; i < 3; i++) {
      final f = i / 3;
      _line(canvas, -70 + 16 * f, -37 - 13 * f, 70 - 16 * f, -37 - 13 * f, c.tile, 0.7);
    }
    for (var i = -9; i <= 9; i++) {
      _line(canvas, i * 7.3, -37.4, i * 5.7, -49.6, c.tile, 0.45);
    }
    _line(canvas, -70, -37, 70, -37, c.wood, 1.6);
    _line(canvas, -54, -50.4, 54, -50.4, c.edge, 0.7);
    for (final x in const [-62.0, -38.0, -15.0, 15.0, 38.0, 62.0]) {
      _box(canvas, x - 1.7, -36, 3.4, 25, c.wood);
      _box(canvas, x - 2.8, -37, 5.6, 2.2, c.wood);
      _box(canvas, x - 2.8, -13, 5.6, 2.2, c.wood);
    }
    _box(canvas, -66, -11, 132, 7, c.step);
    _line(canvas, -66, -11, 66, -11, c.edge, 0.5);

    // The board: "library" in Tamil. It takes the sixth and seventh lamp.
    _box(canvas, -23, -47.5, 46, 9.5, c.wood);
    final board = TextPainter(
      text: TextSpan(
        text: 'நூலகம்',
        style: TextStyle(
          fontSize: 6.4,
          height: 1,
          fontWeight: FontWeight.w600,
          color: Color.lerp(const Color(0xFFC9A877), const Color(0xFFFFE0A8), (_on(5) + _on(6)) / 2),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    board.paint(canvas, Offset(-board.width / 2, -42.7 - board.height / 2));
    board.dispose();
  }

  void _bank(Canvas canvas, _Tones c, double reach) {
    canvas.drawPath(
      Path()
        ..moveTo(-reach, 3)
        ..lineTo(-reach, -9)
        ..lineTo(-190, -9)
        ..cubicTo(-140, -10, -110, -5, -66, -5)
        ..lineTo(66, -5)
        ..cubicTo(110, -5, 140, -9, 190, -8)
        ..lineTo(reach, -8)
        ..lineTo(reach, 3)
        ..close(),
      _fill(c.ground),
    );
    // Steps down to the water.
    for (var i = 0; i < 3; i++) {
      final y = -5 + i * 2.8;
      _box(canvas, -26.0 - i * 7, y, 52.0 + i * 14, 2.9, i.isOdd ? c.step : c.wallLow);
      _line(canvas, -26.0 - i * 7, y, 26.0 + i * 7, y, c.edge, 0.35);
    }
  }

  /// A palmyra palm: a bare trunk under a round crown of stiff fans.
  static void _palmyra(Canvas canvas, Color c, double x, double h, double s) {
    _shape(canvas, [Offset(x - 2.6 * s, -4), Offset(x - 1.5 * s, -h), Offset(x + 1.5 * s, -h), Offset(x + 2.6 * s, -4)], c);
    for (var i = 0; i < 13; i++) {
      final l = (i.isOdd ? 15 : 18) * s;
      canvas.save();
      canvas.translate(x, -h);
      canvas.rotate((-200 + i * 18.5) * math.pi / 180);
      _line(canvas, 0, 0, l * 0.5, 0, c, 0.8 * s);
      canvas.translate(l * 0.45, 0);
      for (var k = -4; k <= 4; k++) {
        canvas.save();
        canvas.rotate(k * 0.24);
        _shape(canvas, [Offset(0, -0.5 * s), Offset(l * (0.72 - k.abs() * 0.05), 0), Offset(0, 0.5 * s)], c);
        canvas.restore();
      }
      canvas.restore();
    }
    for (var i = 0; i < 4; i++) {
      canvas.drawCircle(Offset(x - 3 * s + i * 2 * s, -h + 3 * s), 1.7 * s, _fill(c));
    }
  }

  /// A coconut palm: a leaning trunk and drooping fronds with their leaflets.
  static void _coconut(Canvas canvas, Color c) {
    const top = Offset(122, -104);
    canvas.drawPath(
      Path()
        ..moveTo(140, -4)
        ..quadraticBezierTo(142, top.dy * 0.55, top.dx, top.dy),
      _pen(c, 3.4),
    );
    const fronds = [
      Offset(-30, 8), Offset(-27, -8), Offset(-15, -17), Offset(4, -20),
      Offset(20, -13), Offset(30, 0), Offset(27, 14), Offset(-20, 20),
    ];
    for (final f in fronds) {
      final mid = top + Offset(f.dx * 0.55, (f.dy - 13) * 0.62);
      final tip = top + f + const Offset(0, 6);
      canvas.drawPath(
        Path()
          ..moveTo(top.dx, top.dy)
          ..quadraticBezierTo(mid.dx, mid.dy, tip.dx, tip.dy),
        _pen(c, 1),
      );
      for (var k = 2; k <= 15; k++) {
        final t = k / 15;
        final p = top * ((1 - t) * (1 - t)) + mid * (2 * (1 - t) * t) + tip * (t * t);
        final l = 9.5 * math.sin(math.pi * (0.16 + 0.8 * t));
        canvas.drawLine(p, p + Offset(f.dx.sign * l * 0.35, l), _pen(c, 0.8));
        canvas.drawLine(p, p + Offset(f.dx.sign * l * 0.62, -l * 0.35), _pen(c, 0.8));
      }
    }
    for (final d in const [Offset(-2.6, 2.4), Offset(1.6, 3), Offset(-0.4, 4.4)]) {
      canvas.drawCircle(top + d, 2.1, _fill(c));
    }
  }

  /// The mascot on the bank, eyes down on a book, with a lantern beside it.
  void _reader(Canvas canvas, _Tones c) {
    const x = 96.0;
    const lamp = Offset(x + 21, -10);
    _glow(canvas, lamp, 34, 0.55 * (1 - 0.8 * day));
    _box(canvas, lamp.dx - 3, -6.5, 6, 1.8, c.wood);
    _box(canvas, lamp.dx - 2.6, -15, 5.2, 1.6, c.wood);
    canvas.drawOval(Rect.fromCenter(center: lamp, width: 5.2, height: 7.4), _fill(const Color(0xFFFFD27F)));
    canvas.drawArc(
      Rect.fromCircle(center: Offset(lamp.dx, -15), radius: 2.6), math.pi, math.pi, false, _pen(c.wood, 0.8));

    // Same proportions as Mascot (52 across), here 24.
    final skin = _fill(EwColors.dark.good);
    canvas.save();
    canvas.translate(x - 12, -31);
    canvas.scale(12 / 26);
    canvas.drawCircle(const Offset(26, 26), 26, skin);
    canvas.drawPath(
      Path()
        ..moveTo(13.5, 23)
        ..quadraticBezierTo(18, 27, 22.5, 23)
        ..moveTo(29.5, 23)
        ..quadraticBezierTo(34, 27, 38.5, 23)
        ..moveTo(22, 33)
        ..quadraticBezierTo(26, 36, 30, 33),
      _pen(EwColors.dark.bg, 3),
    );
    canvas.restore();

    canvas.save();
    canvas.translate(x, -10);
    _shape(
      canvas,
      const [Offset(-11, -5), Offset(0, -2.4), Offset(11, -5), Offset(11, 3.4), Offset(0, 6), Offset(-11, 3.4)],
      const Color(0xFFC2446F),
    );
    for (final s in const [-1.0, 1.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(0, -3)
          ..quadraticBezierTo(s * 5, -6.6, s * 10, -5.4)
          ..lineTo(s * 10, 2)
          ..quadraticBezierTo(s * 5, 0.8, 0, 4.4)
          ..close(),
        _fill(EwColors.dark.text),
      );
      for (var i = 0; i < 3; i++) {
        canvas.drawPath(
          Path()
            ..moveTo(s * 2, -2.2 + i * 1.9)
            ..quadraticBezierTo(s * 5, -4 + i * 1.9, s * 8.4, -3.4 + i * 1.9),
          _pen(EwColors.dark.muted, 0.55),
        );
      }
      canvas.drawCircle(Offset(s * 10.6, 1.4), 2.5, skin); // hands
    }
    _line(canvas, 0, -3, 0, 4.4, const Color(0xFFC9BFB2), 0.55);
    canvas.restore();
  }

  @override
  bool shouldRepaint(VillagePainter old) =>
      old.day != day || old.lit != lit || old.origin != origin || old.unit != unit;
}
