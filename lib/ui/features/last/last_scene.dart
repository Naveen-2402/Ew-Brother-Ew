import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../domain/models.dart' show LastLook;
import '../focus/scene_tools.dart';
import '../play/game_scene.dart';
import '../today/sky_scene.dart';

/// The Last time page's pictures: a jar of fireflies that goes dark with time, or an hourglass
/// whose sand runs out.

/// Height of the picture over a thing's name. The jar hangs from y 8, the hourglass stands on [shelfY].
const thingTall = 150.0;
const shelfY = 136.0;

/// The page behind: a night over the hills, or a violet dusk with dust in the air.
class LastBackPainter extends CustomPainter {
  const LastBackPainter(this.look);

  final LastLook look;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final jars = look == LastLook.jars;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, h),
          jars
              ? const [Color(0xFF0E1636), Color(0xFF26305E), Color(0xFF54406E), Color(0xFF2A2440)]
              : const [Color(0xFF14122E), Color(0xFF2C2050), Color(0xFF4A2E58)],
          jars ? const [0, 0.5, 0.8, 1] : const [0, 0.6, 1],
        ),
    );
    final dot = Paint();
    if (!jars) {
      for (var i = 0; i < 70; i++) {
        dot.color = const Color(0xFFFFE0B0).withValues(alpha: 0.08 + 0.22 * scatter(i, 3));
        canvas.drawCircle(Offset(scatter(i, 1) * w, scatter(i, 2) * h), 0.5 + scatter(i, 4), dot);
      }
      return;
    }
    for (var i = 0; i < 130; i++) {
      dot.color = const Color(0xFFDCE8FF).withValues(alpha: 0.2 + 0.5 * scatter(i, 3));
      canvas.drawCircle(Offset(scatter(i, 1) * w, scatter(i, 2) * h * 0.54), 0.4 + 0.6 * scatter(i, 4), dot);
    }
    final l = SkyLight(20.5);
    paintFarHills(canvas, l, size, h - 72);
    paintFirs(canvas, l, w, h - 72);
    canvas.drawRect(Rect.fromLTRB(0, h - 54, w, h), Paint()..color = const Color(0xFF101A2C));
    paintGrass(canvas, l, w, h - 50, h, 150);
  }

  @override
  bool shouldRepaint(LastBackPainter old) => old.look != look;
}

/// What one row of things hangs from or stands on.
class RowPainter extends CustomPainter {
  const RowPainter({required this.look, required this.row});

  final LastLook look;
  final int row;

  @override
  void paint(Canvas canvas, Size size) {
    if (look == LastLook.jars) {
      paintBranch(canvas, size.width, row == 0 ? 13 : 7, row);
    } else {
      paintBoard(canvas, Rect.fromLTRB(18, shelfY, size.width - 18, shelfY + 9));
    }
  }

  @override
  bool shouldRepaint(RowPainter old) => old.look != look || old.row != row;
}

/// The shelf the hourglasses stand on.
void paintBoard(Canvas canvas, Rect r) => canvas.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(4)),
      Paint()..shader = ui.Gradient.linear(r.topLeft, r.bottomLeft, const [Color(0xFF7A5A8A), Color(0xFF32224A)]),
    );

/// A leafy branch from edge to edge, about y 2 to 20.
void paintBranch(Canvas canvas, double w, double thick, int seed) {
  final flip = seed.isOdd;
  canvas.save();
  if (flip) {
    canvas.translate(w, 0);
    canvas.scale(-1, 1);
  }
  canvas.drawPath(
    Path()
      ..moveTo(-10, 4)
      ..cubicTo(w * 0.25, 13, w * 0.5, -8, w + 10, 9)
      ..lineTo(w + 10, 9 + thick * 0.7)
      ..cubicTo(w * 0.55, thick - 8, w * 0.28, 13 + thick * 1.1, -10, 4 + thick * 1.2)
      ..close(),
    Paint()..color = const Color(0xFF1C1426),
  );
  final leaf = Paint();
  for (var i = 0; i < w / 8; i++) {
    final x = scatter(i, 31 + seed) * w;
    canvas.save();
    canvas.translate(x, 6 + thick * 0.4 + 6 * math.sin(x / 60));
    canvas.rotate(scatter(i, 32 + seed) * 6);
    leaf.color = mixColor(const Color(0xFF2A5048), const Color(0xFF3E7058), scatter(i, 33 + seed));
    canvas.drawOval(Rect.fromCenter(center: const Offset(8, 0), width: 18, height: 7.2), leaf);
    canvas.restore();
  }
  canvas.restore();
}

/// How many fireflies live in a jar.
double fliesFor(double fresh) => (1 + 9 * fresh).roundToDouble();

/// One thing, [fresh] 1 (just done) to 0 (time again).
class ThingPainter extends CustomPainter {
  ThingPainter({
    required this.look,
    required this.fresh,
    required this.waiting,
    required this.seed,
    required this.time,
    this.turn,
    this.flies,
    this.alone = false,
    super.repaint,
  });

  final LastLook look;
  final double Function() fresh;
  final bool waiting;
  final int seed;
  final double Function() time;

  /// 0 to 1 while the hourglass is being turned over.
  final double Function()? turn;

  /// While fireflies are on their way: how many are there so far.
  final double Function()? flies;

  /// Brings its own branch or shelf.
  final bool alone;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn for a cell [thingTall] high; a bigger one shows it bigger.
    final k = size.height / thingTall;
    canvas.save();
    canvas.translate(size.width / 2, 0);
    canvas.scale(k);
    if (alone) {
      final half = size.width / 2 / k;
      canvas.save();
      canvas.translate(-half, 0);
      if (look == LastLook.jars) {
        paintBranch(canvas, 2 * half, 11, 0);
      } else {
        paintBoard(canvas, Rect.fromLTRB(22, shelfY, 2 * half - 22, shelfY + 9));
      }
      canvas.restore();
    }
    final f = fresh();
    if (look == LastLook.jars) {
      canvas.translate(0, 84);
      paintJar(canvas, fresh: f, flies: flies?.call() ?? fliesFor(f), seed: seed, now: time());
    } else {
      canvas.translate(0, shelfY - 6 * 1.12);
      canvas.scale(1.12);
      final color = waiting ? const Color(0xFFFF8A5A) : (f < 0.5 ? const Color(0xFFFFC04A) : const Color(0xFF7ADCC0));
      paintHourglass(canvas, f, color, turn: turn?.call() ?? 1, now: time());
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(ThingPainter old) => true;
}

/// A jar around (0, 16), hanging from 42 px above its lid. Up to ten fireflies; a part of one in
/// [flies] is one that comes in from the side.
void paintJar(Canvas canvas, {required double fresh, required double flies, required int seed, required double now}) {
  canvas.save();
  canvas.translate(0, -76);
  canvas.rotate(0.028 * math.sin(now * 0.9 + seed * 1.7));
  canvas.translate(0, 76);
  canvas.drawLine(
    const Offset(0, -74),
    const Offset(0, -42),
    Paint()
      ..color = const Color(0x99C8B4A0)
      ..strokeWidth = 1.2,
  );
  if (fresh > 0.05) paintGlow(canvas, const Offset(0, 16), 30 + 66 * fresh, const Color(0xFFE8E070), 0.16 + 0.40 * fresh);
  final body = RRect.fromLTRBR(-25, -20, 25, 52, const Radius.circular(13));
  canvas.drawRRect(body, Paint()..color = const Color(0x21BED7FF));

  // A twig to sit on.
  final twig = Paint()
    ..color = const Color(0xCC4A6A50)
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 1.6;
  canvas.drawPath(
    Path()
      ..moveTo(-11, 50)
      ..quadraticBezierTo(-4, 34, 9, 24),
    twig,
  );
  final leaf = Paint()..color = const Color(0xCC5E9068);
  for (final (x, y, a) in const [(-6.0, 39.0, -2.4), (1.0, 31.0, 0.1), (8.0, 25.0, -0.9)]) {
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(a);
    canvas.drawOval(const Rect.fromLTRB(0, -2.4, 10, 2.4), leaf);
    canvas.restore();
  }

  final fly = Paint();
  for (var i = 0; i < 10; i++) {
    final here = (flies - i).clamp(0.0, 1.0);
    if (here <= 0) continue;
    final phase = scatter(i, seed + 40) * 6.28;
    final slow = 0.5 + 0.5 * scatter(i, seed + 41);
    // Tired ones sit low.
    final lively = math.min(1.0, fresh * 3);
    final home = Offset(
      -14 + 28 * scatter(i, seed + 50) + 5 * lively * math.sin(now * slow + phase),
      ui.lerpDouble(43, -8 + 48 * scatter(i, seed + 60), lively)! + 4 * lively * math.cos(now * slow * 1.3 + phase),
    );
    final side = i.isEven ? 1.0 : -1.0;
    final outside = Offset(side * (80 + 60 * scatter(i, seed + 42)), -40 + 110 * scatter(i, seed + 43));
    final way = here * here * (3 - 2 * here);
    final at = Offset.lerp(outside, home, way)! + Offset(0, -26 * math.sin(math.pi * way));
    final blink = 0.72 + 0.28 * math.sin(now * (1.2 + slow) + phase * 2);
    paintGlow(canvas, at, 10, const Color(0xFFF0FF8A), (0.25 + 0.5 * fresh) * blink * math.min(1.0, here * 2));
    fly.color = fresh < 0.3 ? const Color(0xB3B0A860) : const Color(0xFFFBFFD0).withValues(alpha: math.min(1.0, here * 2) * blink);
    canvas.drawCircle(at, 1.8, fly);
  }

  canvas.drawRRect(
    body,
    Paint()
      ..color = const Color(0x99DCEBFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4,
  );
  canvas.drawRRect(RRect.fromLTRBR(-19, -12, -15.6, 36, const Radius.circular(2)), Paint()..color = const Color(0x66FFFFFF));
  canvas.drawArc(
    Rect.fromCircle(center: const Offset(0, -26), radius: 17),
    math.pi,
    math.pi,
    false,
    Paint()
      ..color = const Color(0xFFA8B0C8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2,
  );
  canvas.drawRRect(
    RRect.fromLTRBR(-21, -29, 21, -19, const Radius.circular(3)),
    Paint()..shader = ui.Gradient.linear(const Offset(-21, 0), const Offset(21, 0), const [Color(0xFFC8A070), Color(0xFF6A4630)]),
  );
  canvas.restore();
}

final _glass = Path()
  ..moveTo(-22, -84)
  ..lineTo(22, -84)
  ..quadraticBezierTo(23, -58, 4, -43)
  ..quadraticBezierTo(23, -28, 22, -2)
  ..lineTo(-22, -2)
  ..quadraticBezierTo(-23, -28, -4, -43)
  ..quadraticBezierTo(-23, -58, -22, -84)
  ..close();

/// An hourglass standing on (0, 6), 98 px tall, with [left] of its sand still on top.
void paintHourglass(Canvas canvas, double left, Color color, {double turn = 1, double now = 0}) {
  canvas.save();
  if (turn < 1) {
    final t = turn * turn * (3 - 2 * turn);
    canvas.translate(0, -43);
    canvas.rotate(math.pi * t);
    canvas.translate(0, 43);
  }
  paintGlow(canvas, const Offset(0, -43), 62, color, 0.18 + 0.2 * left);
  canvas.drawPath(_glass, Paint()..color = const Color(0x1FC8D7FF));
  canvas.save();
  canvas.clipPath(_glass);
  final sand = Paint()
    ..shader = ui.Gradient.linear(
      const Offset(-22, 0),
      const Offset(22, 0),
      [shade(color, 0.35), color, mixColor(color, const Color(0xFF2A1020), 0.45)],
      const [0, 0.5, 1],
    );
  if (left > 0.02) {
    final top = -46 - 32 * left;
    canvas.drawPath(
      Path()
        ..moveTo(-26, top)
        ..quadraticBezierTo(0, top + 5, 26, top)
        ..lineTo(26, -44)
        ..lineTo(-26, -44)
        ..close(),
      sand,
    );
    if (turn >= 1) {
      canvas.drawRect(const Rect.fromLTRB(-0.8, -45, 0.8, -2), sand);
      // Grains on their way down.
      final grain = Paint()..color = shade(color, 0.5);
      for (var i = 0; i < 4; i++) {
        final t = (now * 0.9 + i / 4) % 1;
        canvas.drawCircle(Offset(1.4 * math.sin(i * 2.1), -43 + 38 * t * t), 0.9, grain);
      }
    }
  }
  final heap = 34 * (1 - left);
  canvas.drawPath(
    Path()
      ..moveTo(-26, 0)
      ..lineTo(-26, -2 - heap * 0.45)
      ..quadraticBezierTo(-8, -2 - heap * 0.6, 0, -2 - heap)
      ..quadraticBezierTo(8, -2 - heap * 0.6, 26, -2 - heap * 0.45)
      ..lineTo(26, 0)
      ..close(),
    sand,
  );
  canvas.restore();
  canvas.drawPath(
    _glass,
    Paint()
      ..color = const Color(0xB3E1EBFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3,
  );
  canvas.drawPath(
    Path()
      ..moveTo(-17, -78)
      ..quadraticBezierTo(-17, -62, -8, -52),
    Paint()
      ..color = const Color(0x99FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2,
  );
  final post = Paint()..color = const Color(0xFF8A5638);
  for (final x in const [-25.0, 25.0]) {
    canvas.drawRect(Rect.fromLTRB(x - 1.6, -85, x + 1.6, -1), post);
  }
  for (final y in const [-92.0, -2.0]) {
    canvas.drawRRect(
      RRect.fromLTRBR(-28, y, 28, y + 8, const Radius.circular(3)),
      Paint()..shader = ui.Gradient.linear(Offset(0, y), Offset(0, y + 8), const [Color(0xFFE0A868), Color(0xFF6E4028)]),
    );
  }
  canvas.restore();
}

/// One thing by itself, big. When it was just done, fireflies fly in, or the glass is turned over.
class ThingPicture extends StatefulWidget {
  const ThingPicture({super.key, required this.look, required this.fresh, required this.waiting, required this.seed});

  final LastLook look;
  final double fresh;
  final bool waiting;
  final int seed;

  @override
  State<ThingPicture> createState() => _ThingPictureState();
}

class _ThingPictureState extends State<ThingPicture> with GameLoop<ThingPicture> {
  late double _shown = widget.fresh;
  late double _flies = fliesFor(widget.fresh);
  double _turn = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TickerMode.valuesOf(context).enabled) {
      wake();
    } else {
      rest();
    }
  }

  @override
  void didUpdateWidget(ThingPicture old) {
    super.didUpdateWidget(old);
    if (widget.look == LastLook.glasses && widget.fresh > old.fresh + 0.02) _turn = 0;
    wake();
  }

  @override
  bool step(double dt) {
    if (_turn < 1) {
      _turn = math.min(1.0, _turn + dt / 1.1);
      // Upside down the sand that had run through is on top.
      if (_turn >= 1) _shown = 1 - _shown;
      return true;
    }
    final away = widget.fresh - _shown;
    final more = fliesFor(widget.fresh) - _flies;
    if (away.abs() < 0.003 && more.abs() < 0.01) {
      _shown = widget.fresh;
      _flies = fliesFor(widget.fresh);
      return false;
    }
    final k = math.min(1.0, dt * 1.8);
    _shown += away * k;
    _flies += more * k;
    return true;
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: ThingPainter(
              look: widget.look,
              fresh: () => _shown,
              waiting: widget.waiting,
              seed: widget.seed,
              time: () => time,
              turn: () => _turn,
              flies: () => _flies,
              alone: true,
              repaint: frame,
            ),
          ),
        ),
      );
}
