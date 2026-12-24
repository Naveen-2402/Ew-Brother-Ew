import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'game_scene.dart';

/// The drawn side of Think different: a writing desk by candlelight. Each riddle is a letter; the
/// hint and the answer are envelopes with a wax seal that breaks when tapped. The desk
/// (shaders/desk.frag) and the paper (letter.frag) are still pictures; only the candle moves.

const inkColor = Color(0xFF2B1A10);

/// The middle of the candle, for a screen of [size] with [top] px taken by the app bar.
Offset candleAt(Size size, double top) => Offset(size.width - 46, top + 30);

class DeskPainter extends CustomPainter {
  DeskPainter({required this.candle, required this.desk});

  final Offset candle;
  final ui.FragmentShader? desk;

  @override
  void paint(Canvas canvas, Size size) {
    final s = desk;
    if (s == null) {
      canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF3A2216));
      canvas.drawCircle(candle, 25, Paint()..color = const Color(0xFFB07A2C));
      canvas.drawCircle(candle, 14, Paint()..color = const Color(0xFFFFE9B0));
      return;
    }
    // The order of the uniforms in the shader file.
    s
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, candle.dx)
      ..setFloat(3, candle.dy)
      ..setFloat(4, math.min(size.width, 480) / 360);
    canvas.drawRect(Offset.zero & size, Paint()..shader = s);
  }

  @override
  bool shouldRepaint(DeskPainter old) => false;
}

/// The flame from above, and its light on the desk.
class CandlePainter extends CustomPainter {
  CandlePainter({required this.at, required this.time, required Listenable repaint}) : super(repaint: repaint);

  final Offset at;
  final double Function() time;

  @override
  void paint(Canvas canvas, Size size) {
    final now = time() % 1000;
    final beat = 0.82 + 0.10 * math.sin(now * 7.3) + 0.08 * math.sin(now * 12.7 + 1);
    final u = math.min(size.width, 480) / 360;
    final flame = at + Offset(math.sin(now * 2.1) * 1.6, math.cos(now * 2.7) * 1.4) * u;
    paintGlow(canvas, at, 210 * u, const Color(0xFFFF9A3C), 0.20 * beat);
    paintGlow(canvas, flame, 44 * u, const Color(0xFFFFC868), 0.75 * beat);
    canvas.drawCircle(flame, 4.4 * u, Paint()..color = const Color(0xFFFFB13C));
    canvas.drawCircle(flame, 2.6 * u, Paint()..color = const Color(0xFFFFFBE6));
  }

  @override
  bool shouldRepaint(CandlePainter old) => true;
}

/// A sheet of letter paper, or the front of an envelope.
class SheetPainter extends CustomPainter {
  SheetPainter({required this.paper, required this.seed, this.envelope = false});

  final ui.FragmentShader? paper;
  final int seed;
  final bool envelope;

  @override
  void paint(Canvas canvas, Size size) {
    final s = paper;
    if (s == null) {
      canvas.drawRect(
        (Offset.zero & size).deflate(1),
        Paint()..color = envelope ? const Color(0xFFE2C79A) : const Color(0xFFF6EAD0),
      );
      return;
    }
    // The order of the uniforms in the shader file.
    s
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, 1.05)
      ..setFloat(3, envelope ? 1 : 0)
      ..setFloat(4, seed % 17 + 1.0);
    canvas.drawRect(Offset.zero & size, Paint()..shader = s);
  }

  @override
  bool shouldRepaint(SheetPainter old) => false;
}

/// [child] written on a sheet of paper that lies on the desk.
class Sheet extends StatelessWidget {
  const Sheet({super.key, required this.paper, required this.seed, required this.padding, required this.child});

  final ui.FragmentShader? paper;
  final int seed;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
          boxShadow: [BoxShadow(color: Color(0x99000000), blurRadius: 12, spreadRadius: -4, offset: Offset(-3, 8))],
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: StillPicture(
                painter: SheetPainter(paper: paper, seed: seed),
                id: seed,
                color: Colors.transparent,
              ),
            ),
            Padding(padding: padding, child: child),
          ],
        ),
      );
}

/// A closed envelope. Tapped, its seal breaks and the flap opens; then [onOpened].
class Envelope extends StatefulWidget {
  const Envelope({
    super.key,
    required this.paper,
    required this.seed,
    required this.wax,
    required this.label,
    required this.onTap,
    required this.onOpened,
  });

  static const height = 104.0;

  final ui.FragmentShader? paper;
  final int seed;
  final Color wax;
  final String label;

  /// The seal breaks.
  final VoidCallback onTap;
  final VoidCallback onOpened;

  @override
  State<Envelope> createState() => _EnvelopeState();
}

class _EnvelopeState extends State<Envelope> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 620));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_c.isAnimating || _c.isCompleted) return;
    widget.onTap();
    if (!MediaQuery.disableAnimationsOf(context)) {
      try {
        await _c.forward().orCancel;
      } on TickerCanceled {
        return; // another letter was picked meanwhile
      }
    }
    if (mounted) widget.onOpened();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: widget.label,
        excludeSemantics: true,
        onTap: _open,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _open,
          child: SizedBox(
            height: Envelope.height,
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      boxShadow: [BoxShadow(color: Color(0x99000000), blurRadius: 10, spreadRadius: -3, offset: Offset(-3, 7))],
                    ),
                    child: StillPicture(
                      painter: SheetPainter(paper: widget.paper, seed: widget.seed, envelope: true),
                      id: widget.seed,
                      color: Colors.transparent,
                    ),
                  ),
                ),
                Positioned.fill(
                  child: RepaintBoundary(child: CustomPaint(painter: _FlapPainter(_c, widget.wax))),
                ),
                Positioned(
                  left: 8,
                  right: 8,
                  bottom: 5,
                  child: Text(
                    widget.label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textScaler: TextScaler.noScaling, // the space under the seal is painted
                    style: ewText(15, 720, color: inkColor),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

/// The flap with its wax seal. 0 to 0.4 the seal breaks, then the flap turns up.
class _FlapPainter extends CustomPainter {
  _FlapPainter(this.c, this.wax) : super(repaint: c);

  final Animation<double> c;
  final Color wax;

  @override
  void paint(Canvas canvas, Size size) {
    final crack = (c.value / 0.4).clamp(0.0, 1.0);
    final turn = Curves.easeInOut.transform(((c.value - 0.35) / 0.65).clamp(0.0, 1.0));
    final tip = size.height * 0.56;
    // Seen from above it gets shorter, then points up.
    final y = tip * math.cos(turn * math.pi * 0.86);
    final flap = Path()
      ..moveTo(1, 1)
      ..lineTo(size.width / 2 - 9, y * 0.94)
      ..quadraticBezierTo(size.width / 2, y * 1.04, size.width / 2 + 9, y * 0.94)
      ..lineTo(size.width - 1, 1)
      ..close();
    if (y > 0) canvas.drawPath(flap.shift(const Offset(0, 3)), Paint()..color = const Color(0x40301808));
    canvas.drawPath(
      flap,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, y.abs() < 1 ? 1 : y),
          y > 0 ? const [Color(0xFFEBD3A6), Color(0xFFD9B982)] : const [Color(0xFFC9A46C), Color(0xFFDDBF8C)],
        ),
    );
    canvas.drawPath(
      flap,
      Paint()
        ..color = const Color(0x66906A3A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    if (crack >= 1) return;
    _seal(canvas, Offset(size.width / 2, tip * 0.94), crack);
  }

  void _seal(Canvas canvas, Offset at, double crack) {
    const r = 19.0;
    if (crack == 0) {
      _wax(canvas, at, r);
      return;
    }
    // Two halves along a jagged line, sliding apart and falling away.
    final fall = Curves.easeIn.transform(crack);
    for (final side in const [-1.0, 1.0]) {
      canvas.saveLayer(
        Rect.fromCircle(center: at, radius: r * 4),
        Paint()..color = Colors.white.withValues(alpha: 1 - fall),
      );
      canvas.translate(at.dx + side * (3 + 16 * fall), at.dy + 26 * fall * fall);
      canvas.rotate(side * 0.7 * fall);
      canvas.clipPath(
        Path()
          ..addPolygon([
            const Offset(2, -30),
            const Offset(-3, -12),
            const Offset(4, -4),
            const Offset(-3, 5),
            const Offset(3, 13),
            const Offset(-1, 30),
            Offset(side * 34, 30),
            Offset(side * 34, -30),
          ], true),
      );
      _wax(canvas, Offset.zero, r);
      canvas.restore();
    }
  }

  /// A round of wax with a pressed rim and a star in it.
  void _wax(Canvas canvas, Offset at, double r) {
    Path blob(double k) => Path()
      ..addPolygon([
        for (var i = 0; i < 40; i++)
          at + Offset(math.cos(i * math.pi / 20), math.sin(i * math.pi / 20)) * (r * k * (1 + 0.05 * math.sin(i * 0.94) + 0.035 * math.sin(i * 2.2))),
      ], true);
    final dark = Color.lerp(wax, Colors.black, 0.45)!;
    final light = Color.lerp(wax, Colors.white, 0.45)!;
    canvas.drawPath(blob(1).shift(const Offset(-1, 3)), Paint()..color = const Color(0x73200A04));
    canvas.drawPath(
      blob(1),
      Paint()..shader = ui.Gradient.radial(at - Offset(r * 0.35, r * 0.5), r * 1.7, [light, wax, dark], const [0, 0.42, 1]),
    );
    canvas.drawCircle(
      at,
      r * 0.70,
      Paint()
        ..shader = ui.Gradient.linear(at - Offset(0, r * 0.7), at + Offset(0, r * 0.7), [dark, light])
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
    final star = Path()
      ..addPolygon([
        for (var k = 0; k < 10; k++)
          at + Offset(math.cos(-math.pi / 2 + k * math.pi / 5), math.sin(-math.pi / 2 + k * math.pi / 5)) * (r * (k.isEven ? 0.52 : 0.23)),
      ], true);
    canvas.drawPath(star.shift(const Offset(0, 1)), Paint()..color = light.withValues(alpha: 0.7));
    canvas.drawPath(star, Paint()..color = dark);
  }

  @override
  bool shouldRepaint(_FlapPainter old) => old.wax != wax;
}

/// The stamp on a letter: the moon over the village. [mark]: 0 to 1, the postmark of a solved one
/// coming down on it.
class StampPainter extends CustomPainter {
  StampPainter({required this.mark, required this.number});

  final double mark;
  final int number;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    // Perforated edge.
    final teeth = Path()..addRect(r);
    final holes = Path();
    const gap = 6.0;
    for (var x = gap / 2; x < r.width; x += gap) {
      holes
        ..addOval(Rect.fromCircle(center: Offset(x, 0), radius: 1.8))
        ..addOval(Rect.fromCircle(center: Offset(x, r.height), radius: 1.8));
    }
    for (var y = gap / 2; y < r.height; y += gap) {
      holes
        ..addOval(Rect.fromCircle(center: Offset(0, y), radius: 1.8))
        ..addOval(Rect.fromCircle(center: Offset(r.width, y), radius: 1.8));
    }
    canvas.drawPath(Path.combine(PathOperation.difference, teeth, holes), Paint()..color = const Color(0xFFFFFAEC));

    // Every letter has its own colours.
    final sky = HSLColor.fromAHSL(1, (205.0 + number * 47) % 360, 0.45, 0.34).toColor();
    final art = r.deflate(4.5);
    canvas.save();
    canvas.clipRect(art);
    canvas.drawRect(
      art,
      Paint()..shader = ui.Gradient.linear(art.topCenter, art.bottomCenter, [sky, Color.lerp(sky, const Color(0xFFFFC08A), 0.55)!]),
    );
    canvas.drawCircle(
      Offset(art.left + art.width * (0.28 + 0.44 * pick(number, 2)), art.top + art.height * 0.30),
      5.5,
      Paint()..color = const Color(0xFFFFF4CC),
    );
    final land = Paint()..color = Color.lerp(sky, Colors.black, 0.55)!;
    canvas.drawPath(
      Path()
        ..moveTo(art.left, art.bottom)
        ..lineTo(art.left, art.bottom - 11)
        ..quadraticBezierTo(art.center.dx, art.bottom - 19, art.right, art.bottom - 9)
        ..lineTo(art.right, art.bottom)
        ..close(),
      land,
    );
    for (final (x, h) in [(0.24, 9.0), (0.52, 13.0), (0.78, 8.0)]) {
      final at = Offset(art.left + art.width * x, art.bottom - 11);
      canvas.drawRect(Rect.fromLTRB(at.dx - 3.5, at.dy - h * 0.5, at.dx + 3.5, at.dy + 6), land);
      canvas.drawPath(
        Path()..addPolygon([Offset(at.dx - 5, at.dy - h * 0.5), Offset(at.dx, at.dy - h), Offset(at.dx + 5, at.dy - h * 0.5)], true),
        land,
      );
      canvas.drawRect(Rect.fromCenter(center: at, width: 2.4, height: 3), Paint()..color = const Color(0xFFFFD27A));
    }
    canvas.restore();
    if (mark <= 0) return;

    // The postmark.
    canvas.save();
    canvas.translate(-4, r.height * 0.72);
    canvas.rotate(-0.30);
    canvas.scale(1 + 1.2 * (1 - Curves.easeIn.transform(mark)));
    final ink = const Color(0xFF1E7A3C).withValues(alpha: 0.88 * mark);
    final line = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    canvas.drawCircle(Offset.zero, 24, line);
    canvas.drawCircle(Offset.zero, 19.5, line..strokeWidth = 0.9);
    for (var i = -1; i <= 1; i++) {
      canvas.drawPath(
        Path()
          ..moveTo(26, i * 7.0)
          ..cubicTo(33, i * 7.0 - 4, 38, i * 7.0 + 4, 46, i * 7.0),
        line..strokeWidth = 1.5,
      );
    }
    final t = TextPainter(
      text: TextSpan(text: 'SOLVED', style: ewText(10.5, 800, width: 80, color: ink, letterSpacing: 0.4)),
      textDirection: TextDirection.ltr,
    )..layout();
    t.paint(canvas, Offset(-t.width / 2, -t.height / 2));
    t.dispose();
    canvas.restore();
  }

  @override
  bool shouldRepaint(StampPainter old) => old.mark != mark || old.number != number;
}
