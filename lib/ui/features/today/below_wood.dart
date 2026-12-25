import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../play/game_scene.dart';
import 'sky_scene.dart';

/// The lower half of Today in a wood at night: a signpost for the tasks, a lantern on a rope for
/// each habit and the owl of the alerts.

/// The wood from the page above down to the moss. Painted once.
class WoodPainter extends CustomPainter {
  const WoodPainter({required this.page, required this.foot});

  /// The colour of the page above, which goes over into the wood.
  final Color page;

  /// What the bar at the bottom covers.
  final double foot;

  static const _down = [Color(0xFF1C1524), Color(0xFF12202E), Color(0xFF173A42), Color(0xFF12303A), Color(0xFF0A1820)];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), _down, const [0, 0.2, 0.55, 0.8, 1]),
    );
    final ground = h - foot - 16;

    // Rows of firs, the nearer the darker, with mist between them.
    final rows = math.max(3, ((ground - 220) / 110).floor());
    final wide = w / 360;
    for (var r = 0; r < rows; r++) {
      final y = ground - 40 - (rows - 1 - r) * 110;
      final count = ((11 - math.min(r, 4)) * wide).round();
      final fir = Paint()..color = mixColor(const Color(0xFF2C5A60), const Color(0xFF0C2028), r / (rows - 1)).withValues(alpha: 0.85);
      for (var i = 0; i < count; i++) {
        _fir(canvas, Offset((i + scatter(i, 50 + r)) * (w + 40) / count - 20, y + 40), 142 + 90 * scatter(i, 60 + r), fir);
      }
      final mist = Rect.fromLTRB(0, y - 50, w, y + 70);
      canvas.drawRect(
        mist,
        Paint()
          ..shader = ui.Gradient.linear(
            mist.topLeft,
            mist.bottomLeft,
            [const Color(0x006EAAAA), const Color(0xFF6EAAAA).withValues(alpha: math.max(0.04, 0.15 - 0.025 * r)), const Color(0x006EAAAA)],
            const [0, 0.6, 1],
          ),
      );
    }
    _trunk(canvas, -3, 24, h, 3);
    _trunk(canvas, w + 4, 26, h, 8);

    final moss = Path()..moveTo(0, h);
    for (var x = 0.0; x <= w + 6; x += 6) {
      moss.lineTo(x, ground + 6 - 10 * math.sin(x / 70 + 1) - 4 * math.sin(x / 23));
    }
    moss
      ..lineTo(w + 6, h)
      ..close();
    canvas.drawPath(
      moss,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, ground - 10),
          Offset(0, h),
          const [Color(0xFF2C5A4A), Color(0xFF1A3A38), Color(0xFF0C1E24)],
          const [0, 0.4, 1],
        ),
    );
    paintGrass(canvas, SkyLight(22), w, ground, h, (w * (h - ground) / 220).round(), seed: 4, even: true);
    for (final (x, up, s, color) in [
      (24.0, 2.0, 1.1, const Color(0xFF6AE8D0)),
      (42.0, -6.0, 0.75, const Color(0xFF6AE8D0)),
      (w - 34, 4.0, 1.2, const Color(0xFFF08AC0)),
      (w - 15, -6.0, 0.8, const Color(0xFFF08AC0)),
      (w * 0.52, 6.0, 0.7, const Color(0xFF9AD8FF)),
    ]) {
      _mushroom(canvas, Offset(x, ground - up), s, color);
    }

    final top = Rect.fromLTWH(0, 0, w, 60);
    canvas.drawRect(top, Paint()..shader = ui.Gradient.linear(top.topLeft, top.bottomLeft, [page, page.withValues(alpha: 0)]));
  }

  void _fir(Canvas canvas, Offset at, double tall, Paint paint) {
    for (var k = 0; k < 3; k++) {
      final y = at.dy - tall * k * 0.27;
      final half = tall * (0.34 - 0.08 * k);
      canvas.drawPath(Path()..addPolygon([Offset(at.dx - half, y), Offset(at.dx, y - tall * 0.52), Offset(at.dx + half, y)], true), paint);
    }
  }

  void _trunk(Canvas canvas, double x, double wide, double h, int seed) {
    final shape = Path()
      ..moveTo(x - wide * 0.5, 0)
      ..cubicTo(x - wide * 0.42, h * 0.4, x - wide * 0.6, h * 0.7, x - wide * 1.05, h)
      ..lineTo(x + wide * 1.05, h)
      ..cubicTo(x + wide * 0.6, h * 0.7, x + wide * 0.42, h * 0.4, x + wide * 0.5, 0)
      ..close();
    canvas.drawPath(
      shape,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(x - wide * 0.6, 0),
          Offset(x + wide * 0.6, 0),
          const [Color(0xFF0C1420), Color(0xFF24303A), Color(0xFF0A101C)],
          const [0, 0.5, 1],
        ),
    );
    canvas.save();
    canvas.clipPath(shape);
    final bark = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    for (var i = 0; i * 23 < h; i++) {
      final at = Offset(x - wide * 0.5 + scatter(i, seed) * wide, 6 + i * 23.0);
      canvas.drawLine(
        at,
        at + Offset(3 * (scatter(i, seed + 2) - 0.5), 34),
        bark..color = i.isOdd ? const Color(0x24789696) : const Color(0x59000000),
      );
    }
    canvas.restore();
  }

  void _mushroom(Canvas canvas, Offset at, double s, Color color) {
    paintGlow(canvas, at - Offset(0, 10 * s), 30 * s, color, 0.42);
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(s);
    canvas.drawPath(
      Path()
        ..moveTo(-2.6, 0)
        ..quadraticBezierTo(-1.4, -6, -2, -11)
        ..lineTo(2, -11)
        ..quadraticBezierTo(1.4, -6, 2.6, 0),
      Paint()..color = const Color(0xFFD8E4E0),
    );
    canvas.drawPath(
      Path()
        ..moveTo(-9, -10)
        ..quadraticBezierTo(-7, -20, 0, -20)
        ..quadraticBezierTo(7, -20, 9, -10)
        ..quadraticBezierTo(0, -7, -9, -10),
      Paint()
        ..shader = ui.Gradient.linear(const Offset(0, -20), const Offset(0, -8), [mixColor(color, const Color(0xFFFFFFFF), 0.45), color]),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(WoodPainter old) => old.page != page || old.foot != foot;
}

/// Fireflies at both edges, clear of the words, and over the moss.
class FirefliesPainter extends CustomPainter {
  FirefliesPainter({required this.time, required this.foot, required Listenable repaint}) : super(repaint: repaint);

  final double Function() time;
  final double foot;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final now = time() % 1000;
    final ground = size.height - foot;
    for (var i = 0; i < 18; i++) {
      final on = 0.25 + 0.75 * math.pow(math.max(0, math.sin(now * 0.7 + i * 2.1)), 2);
      final Offset home;
      if (i < 9) {
        home = Offset(20 + scatter(i, 140) * (w - 40), ground - 8 - scatter(i, 141) * 66);
      } else {
        final edge = 5 + 9 * scatter(i, 140);
        home = Offset(i.isOdd ? edge : w - edge, 60 + scatter(i, 141) * math.max(0, ground - 180));
      }
      final sway = i < 9 ? 14.0 : 4.0;
      final at = home + Offset(sway * math.sin(now * 0.31 + i * 1.7), 8 * math.sin(now * 0.47 + i * 2.3));
      paintGlow(canvas, at, 11, const Color(0xFFE6FF8A), 0.55 * on);
      canvas.drawCircle(at, 1.3, Paint()..color = const Color(0xFFF6FFD0).withValues(alpha: on));
    }
  }

  @override
  bool shouldRepaint(FirefliesPainter old) => old.foot != foot;
}

/// The post the signs are nailed to.
class PostPainter extends CustomPainter {
  const PostPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final post = Rect.fromLTRB(13, -4, 22, size.height + 14);
    canvas.drawRect(
      post,
      Paint()..shader = ui.Gradient.linear(post.topLeft, post.topRight, const [Color(0xFF7A5A40), Color(0xFF34241E)]),
    );
  }

  @override
  bool shouldRepaint(PostPainter old) => false;
}

/// A wooden sign that points to the right.
class SignPainter extends CustomPainter {
  const SignPainter({required this.wood, required this.seed});

  final Color wood;
  final int seed;

  /// How far the point reaches past the board.
  static const point = 14.0;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final shape = Path()..addPolygon([Offset.zero, Offset(w - point, 0), Offset(w, h / 2), Offset(w - point, h), Offset(0, h)], true);
    canvas.drawPath(
      shape.shift(const Offset(0, 3)),
      Paint()
        ..color = const Color(0x80000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.save();
    canvas.clipPath(shape);
    for (var i = 0; i < 2; i++) {
      final r = Rect.fromLTWH(0, h * i / 2, w, h / 2);
      final c = mixColor(wood, const Color(0xFF140A10), 0.10 + 0.20 * scatter(i, seed));
      canvas.drawRect(
        r,
        Paint()
          ..shader = ui.Gradient.linear(
            r.topLeft,
            r.bottomLeft,
            [mixColor(c, const Color(0xFFFFC890), 0.10), c, mixColor(c, const Color(0xFF000000), 0.5)],
            const [0, 0.92, 1],
          ),
      );
      final grain = Paint()
        ..color = const Color(0x2E140808)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8;
      for (var k = 0; k < 3; k++) {
        final y = r.top + r.height * (0.2 + 0.25 * k);
        canvas.drawPath(
          Path()
            ..moveTo(0, y)
            ..cubicTo(w * 0.3, y + 5 * (scatter(i, seed + k) - 0.5), w * 0.7, y - 5 * (scatter(i, seed + k + 4) - 0.5), w, y),
          grain,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SignPainter old) => old.wood != wood || old.seed != seed;
}

/// Height of the rope at [x] of [w], px below the top of a row of lanterns.
double ropeAt(double x, double w) => 4 + 20 * math.sin(math.pi * x / w);

class RopePainter extends CustomPainter {
  const RopePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Path()..moveTo(0, ropeAt(0, size.width));
    for (var i = 1; i <= 45; i++) {
      final x = size.width * i / 45;
      p.lineTo(x, ropeAt(x, size.width));
    }
    canvas.drawPath(
      p,
      Paint()
        ..color = const Color(0xFF8A6E50)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
  }

  @override
  bool shouldRepaint(RopePainter old) => false;
}

const lanternColors = [
  Color(0xFFFFB84A),
  Color(0xFFFF7A5A),
  Color(0xFFFFC860),
  Color(0xFFF06A8A),
  Color(0xFFB4D86A),
  Color(0xFFFF9A6A),
];

/// A paper lantern that hangs from [rope] px and fills with light from below, up to [lit].
class LanternPainter extends CustomPainter {
  const LanternPainter({required this.color, required this.lit, required this.rope, required this.seed});

  final Color color;
  final double lit;
  final double rope;
  final int seed;

  static const tall = 138.0;

  /// The middle of the lantern.
  static double middle(double rope, int seed) => rope + 60 + 9 * scatter(seed, 17);

  static final _paper = Path()
    ..moveTo(-14, -31)
    ..cubicTo(-31, -24, -31, 24, -14, 31)
    ..lineTo(14, 31)
    ..cubicTo(31, 24, 31, -24, 14, -31)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    const dark = Color(0xFF3A3650);
    final x = size.width / 2;
    final y = middle(rope, seed);
    canvas.drawLine(
      Offset(x, rope),
      Offset(x, y - 32),
      Paint()
        ..color = const Color(0xB3D2BEA0)
        ..strokeWidth = 1.1,
    );
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(0.94);
    if (lit > 0) paintGlow(canvas, Offset.zero, 62, color, 0.20 + 0.44 * lit);
    final edge = lit.clamp(0.02, 0.98);
    canvas.drawPath(
      _paper,
      Paint()
        ..shader = ui.Gradient.linear(const Offset(0, 31), const Offset(0, -31), [
          mixColor(dark, mixColor(color, const Color(0xFFFFF6D0), 0.45), lit),
          mixColor(dark, color, lit <= 0 ? 0.25 : 0.25 + 0.75 * lit),
          mixColor(const Color(0xFF34304A), mixColor(color, const Color(0xFF502030), 0.2), lit),
        ], [0, edge, 1]),
    );
    canvas.save();
    canvas.clipPath(_paper);
    if (lit > 0) {
      final flame = Offset(0, 16 - 14 * lit);
      canvas.drawCircle(
        flame,
        32,
        Paint()
          ..shader = ui.Gradient.radial(flame, 32, [
            const Color(0xFFFFFAD6).withValues(alpha: math.min(1, 0.85 * lit + 0.1)),
            const Color(0x00FFF0B4),
          ]),
      );
    }
    final rib = Paint()
      ..color = const Color(0x4728101E)
      ..style = PaintingStyle.stroke;
    for (var k = -3; k <= 3; k++) {
      canvas.drawPath(
        Path()
          ..moveTo(-32, k * 8.6)
          ..quadraticBezierTo(0, k * 8.6 + 3, 32, k * 8.6),
        rib,
      );
    }
    canvas.restore();
    final cap = Paint()..color = const Color(0xFF4A3028);
    for (final top in const [-35.0, 31.0]) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(-15, top, 30, 4.6), const Radius.circular(2)), cap);
    }
    canvas.drawLine(
      const Offset(0, 36),
      const Offset(0, 46),
      Paint()
        ..color = const Color(0xFFC85A50)
        ..strokeWidth = 1.8,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(LanternPainter old) => old.lit != lit || old.color != color || old.rope != rope || old.seed != seed;
}

/// The owl on its branch at the right edge: asleep, or awake ([awake] 1) while an alert is set.
class OwlPainter extends CustomPainter {
  OwlPainter({required this.awake, required this.time, super.repaint});

  final double awake;
  final double Function() time;

  static const size = Size(170, 122);

  @override
  void paint(Canvas canvas, Size size) {
    final now = time() % 1000;
    final bark = Paint()
      ..color = const Color(0xFF2C221E)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 11;
    canvas.drawPath(
      Path()
        ..moveTo(178, 100)
        ..quadraticBezierTo(110, 80, 36, 92),
      bark,
    );
    canvas.drawPath(
      Path()
        ..moveTo(170, 94)
        ..quadraticBezierTo(110, 75, 42, 87),
      bark
        ..color = const Color(0x7396826E)
        ..strokeWidth = 2,
    );
    final leaf = Paint()..color = const Color(0xFF3E7A58);
    for (final (x, y, a) in const [(46.0, 88.0, 2.6), (38.0, 96.0, 3.4), (66.0, 83.0, -2.0), (146.0, 84.0, -1.2)]) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(a);
      canvas.drawOval(Rect.fromCenter(center: const Offset(8, 0), width: 18, height: 7.6), leaf);
      canvas.restore();
    }

    canvas.save();
    canvas.translate(104, 80);
    // Breathes, slower when asleep.
    canvas.scale(1.18, 1.18 * (1 + 0.012 * math.sin(now * (1.1 + awake))));
    canvas.drawPath(
      Path()
        ..moveTo(-17, -40)
        ..lineTo(-13, -52)
        ..quadraticBezierTo(0, -45, 13, -52)
        ..lineTo(17, -40)
        ..cubicTo(25, -18, 18, 4, 0, 4)
        ..cubicTo(-18, 4, -25, -18, -17, -40),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-20, 0),
          const Offset(20, 0),
          const [Color(0xFF8A6A58), Color(0xFF6A4E48), Color(0xFF3A2C38)],
          const [0, 0.5, 1],
        ),
    );
    canvas.drawOval(Rect.fromCenter(center: const Offset(0, -13), width: 22, height: 28), Paint()..color = const Color(0xFFC8AE94));
    final feather = Paint()
      ..color = const Color(0xB35A3C36)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    for (var r = 0; r < 4; r++) {
      for (var k = -1; k <= 1; k++) {
        canvas.drawArc(Rect.fromCircle(center: Offset(k * 6.0 + (r % 2) * 3, -22 + r * 6.0), radius: 2.6), 0, math.pi, false, feather);
      }
    }
    // Awake it blinks now and then.
    final open = awake * (now % 5.3 < 0.16 ? 0.0 : 1.0);
    for (final side in const [-1.0, 1.0]) {
      final eye = Offset(side * 7.4, -35);
      canvas.drawCircle(eye, 8, Paint()..color = const Color(0xFFE4D2BC));
      if (open > 0.5) {
        paintGlow(canvas, eye, 18, const Color(0xFFFFC850), 0.5 * open);
        canvas.drawCircle(eye, 5.8 * open, Paint()..color = const Color(0xFFFFC850));
        canvas.drawCircle(eye, 3 * open, Paint()..color = const Color(0xFF1A1020));
      } else {
        canvas.drawArc(
          Rect.fromCircle(center: eye - const Offset(0, 1.5), radius: 4.6),
          0.3,
          math.pi - 0.6,
          false,
          feather
            ..color = const Color(0xFF4A3238)
            ..strokeWidth = 1.8,
        );
      }
    }
    canvas.drawPath(Path()..addPolygon(const [Offset(-3, -31), Offset(3, -31), Offset(0, -25)], true), Paint()..color = const Color(0xFFF0A850));
    final claw = Paint()
      ..color = const Color(0xFFE8A048)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.4;
    for (final x in const [-7.0, -3.0, 3.0, 7.0]) {
      canvas.drawLine(Offset(x, 3), Offset(x, 7), claw);
    }
    canvas.restore();

    // Zzz
    if (awake > 0.5) return;
    for (var i = 0; i < 2; i++) {
      final t = (now * 0.22 + i * 0.5) % 1;
      final s = 3 + 3 * t;
      final at = Offset(128 + 12 * t, 24 - 20 * t);
      canvas.drawPath(
        Path()
          ..moveTo(at.dx - s, at.dy - s)
          ..lineTo(at.dx + s, at.dy - s)
          ..lineTo(at.dx - s, at.dy + s)
          ..lineTo(at.dx + s, at.dy + s),
        Paint()
          ..color = const Color(0xFFCFE4E0).withValues(alpha: math.sin(math.pi * t) * (1 - awake))
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 1.7,
      );
    }
  }

  @override
  bool shouldRepaint(OwlPainter old) => old.awake != awake;
}
