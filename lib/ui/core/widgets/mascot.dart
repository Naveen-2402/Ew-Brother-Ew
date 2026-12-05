import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../domain/score.dart';
import '../theme.dart';

/// The mascot. Its default face is "ew" (one eye squeezed shut, one brow up, wavy grimace,
/// tongue out), the same geometry as the launcher icon and the native MascotView (52x52 grid).
/// Other [mood]s: sleepy, calm, happy, cheering, worried.
///
/// [animate]: blinks now and then and takes two slow breaths when shown and after a nod or jump
/// (not forever, which would redraw the screen every frame); it nods when [nod] goes up and
/// jumps when [jump] goes up. Still when the phone has animations turned off.
class Mascot extends StatefulWidget {
  const Mascot({
    super.key,
    this.size = 40,
    this.face,
    this.mood = MascotMood.ew,
    this.animate = false,
    this.nod = 0,
    this.jump = 0,
  });

  final double size;
  final Color? face;
  final MascotMood mood;
  final bool animate;
  final int nod;
  final int jump;

  @override
  State<Mascot> createState() => _MascotState();
}

class _MascotState extends State<Mascot> with TickerProviderStateMixin {
  AnimationController? _breathe;
  AnimationController? _blink;
  AnimationController? _act;
  Timer? _blinkTimer;
  bool _jumping = false;

  bool get _live => widget.animate && !MediaQuery.disableAnimationsOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _setLive(_live);
  }

  @override
  void didUpdateWidget(Mascot old) {
    super.didUpdateWidget(old);
    _setLive(_live);
    final act = _act;
    if (act == null) return;
    if (widget.jump > old.jump) {
      _jumping = true;
      act.forward(from: 0);
      _breatheFew();
    } else if (widget.nod > old.nod) {
      _jumping = false;
      act.forward(from: 0);
      _breatheFew();
    }
  }

  Future<void> _breatheFew() async {
    final b = _breathe;
    if (b == null || b.isAnimating) return;
    for (var i = 0; i < 2; i++) {
      await b.forward();
      await b.reverse();
    }
  }

  void _setLive(bool on) {
    if (on == (_breathe != null)) return;
    if (on) {
      _breathe = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
      _blink = AnimationController(vsync: this, duration: const Duration(milliseconds: 160));
      _act = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
      _scheduleBlink();
      _breatheFew();
    } else {
      _stop();
    }
  }

  /// Blinks every 3 to 6 seconds, like a person.
  void _scheduleBlink() {
    _blinkTimer = Timer(Duration(milliseconds: 3000 + math.Random().nextInt(3000)), () async {
      final b = _blink;
      if (b == null) return;
      await b.forward(from: 0);
      await b.reverse();
      if (mounted && _blink == b) _scheduleBlink();
    });
  }

  void _stop() {
    _blinkTimer?.cancel();
    _blinkTimer = null;
    for (final c in [_breathe, _blink, _act]) {
      c?.dispose();
    }
    _breathe = _blink = _act = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final face = widget.face ?? EwColors.dark.good;
    Widget drawn(double blink) => CustomPaint(
          size: Size.square(widget.size),
          painter: _MascotPainter(mood: widget.mood, face: face, ink: EwColors.dark.bg, tongue: c.insta, blink: blink),
        );
    final breathe = _breathe;
    final blink = _blink;
    final act = _act;
    if (breathe == null || blink == null || act == null) return drawn(0);
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge([breathe, blink, act]),
        builder: (context, _) {
          final t = act.isAnimating ? act.value : 0.0;
          final hop = math.sin(math.pi * t);
          return Transform.translate(
            offset: Offset(0, _jumping ? -widget.size * 0.28 * hop : 0),
            child: Transform.rotate(
              angle: _jumping ? 0 : 0.18 * math.sin(math.pi * 2 * t) * (1 - t),
              alignment: Alignment.bottomCenter,
              child: Transform.scale(
                scale: 1 + 0.03 * Curves.easeInOut.transform(breathe.value),
                child: drawn(blink.value),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MascotPainter extends CustomPainter {
  _MascotPainter({required this.mood, required this.face, required this.ink, required this.tongue, required this.blink});

  final MascotMood mood;
  final Color face;
  final Color ink;
  final Color tongue;

  /// 0 = eyes open, 1 = shut (only the round eyes blink).
  final double blink;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 52;
    canvas.save();
    canvas.translate((size.width - 52 * s) / 2, (size.height - 52 * s) / 2);
    canvas.scale(s);

    canvas.drawCircle(const Offset(26, 26), 26, Paint()..color = face);
    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = ink;

    // A round eye that can blink.
    void eye(double x, double y, [double r = 3.5]) => canvas.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: r * 2, height: math.max(0.8, r * 2 * (1 - blink))),
          fill,
        );
    // A closed, curved eye: up for happy, down for sleepy.
    void arc(double x, double y, double lift) => canvas.drawPath(
          Path()
            ..moveTo(x - 4.5, y)
            ..quadraticBezierTo(x, y - lift, x + 4.5, y),
          stroke,
        );

    switch (mood) {
      case MascotMood.ew:
        final t = Path()
          ..moveTo(28, 38)
          ..quadraticBezierTo(28.5, 47, 33, 47)
          ..quadraticBezierTo(37.5, 47, 37, 38)
          ..close();
        canvas.drawPath(t, Paint()..color = tongue);
        canvas.drawPath(
          Path()
            ..moveTo(9, 15)
            ..lineTo(19, 18.5)
            ..moveTo(11, 21)
            ..lineTo(18, 23.5)
            ..lineTo(11, 26)
            ..moveTo(31, 13)
            ..quadraticBezierTo(36.5, 8.5, 43, 12)
            ..moveTo(14, 38)
            ..quadraticBezierTo(18, 34, 22, 38)
            ..quadraticBezierTo(26, 42, 30, 38)
            ..quadraticBezierTo(34, 34, 38, 38),
          stroke,
        );
        eye(36.5, 23);
      case MascotMood.calm:
        eye(18, 22, 3);
        eye(34, 22, 3);
        canvas.drawPath(
          Path()
            ..moveTo(19, 35)
            ..quadraticBezierTo(26, 39.5, 33, 35),
          stroke,
        );
      case MascotMood.happy:
        arc(18, 23, 7);
        arc(34, 23, 7);
        canvas.drawPath(
          Path()
            ..moveTo(15, 32)
            ..quadraticBezierTo(26, 43, 37, 32),
          stroke,
        );
      case MascotMood.cheering:
        arc(18, 21, 8);
        arc(34, 21, 8);
        final mouth = Path()
          ..moveTo(14, 30)
          ..quadraticBezierTo(26, 48, 38, 30)
          ..close();
        canvas.drawPath(mouth, fill);
        canvas.drawCircle(const Offset(26, 39.5), 3.5, Paint()..color = tongue);
      case MascotMood.worried:
        canvas.drawPath(
          Path()
            ..moveTo(12, 16)
            ..lineTo(21, 13.5)
            ..moveTo(31, 13.5)
            ..lineTo(40, 16),
          stroke,
        );
        eye(18, 23, 3);
        eye(34, 23, 3);
        canvas.drawPath(
          Path()
            ..moveTo(18, 39)
            ..quadraticBezierTo(22, 35, 26, 38)
            ..quadraticBezierTo(30, 41, 34, 37),
          stroke,
        );
      case MascotMood.sleepy:
        arc(18, 23, -4);
        arc(34, 23, -4);
        canvas.drawCircle(const Offset(26, 37), 2.6, stroke);
        canvas.drawPath(
          Path()
            ..moveTo(40, 6)
            ..lineTo(46, 6)
            ..lineTo(40, 12)
            ..lineTo(46, 12),
          stroke..strokeWidth = 2,
        );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MascotPainter old) =>
      old.mood != mood || old.face != face || old.tongue != tongue || old.blink != blink;
}
