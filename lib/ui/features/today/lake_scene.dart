import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../play/game_scene.dart';
import 'sky_scene.dart';

/// The village by a lake, under a [SkyScene]: two more pictures for the top of Today (the reeds also
/// stand by the paper boats on Tasks). The shore is painted once per light into a picture, which also
/// gives its own mirror image in the water.

/// Where things are on a lake, in px.
@immutable
class LakeLook {
  const LakeLook({
    required this.from,
    this.right = 8,
    required this.scale,
    this.seed = 0,
    this.squeeze = 1,
    this.pier = false,
    this.reeds = 0,
    this.fade = 34,
  });

  /// Lake 1 on Today: the village on the shore, below the numbers.
  static const below = LakeLook(from: 0.04, scale: 0.70, squeeze: 1.15, reeds: 44);

  /// Lake 2: out on the water, the village far away.
  static const out = LakeLook(from: 0.42, right: 4, scale: 0.62, seed: 40, squeeze: 0.565, pier: true, reeds: 58);

  /// Where the village starts (share of the width) and how far from the right edge it ends.
  final double from;
  final double right;
  final double scale;
  final int seed;

  /// Rows of the shore per row of water: under 1 the mirror image is longer than the shore is high.
  final double squeeze;
  final bool pier;

  /// How high the reeds on the left are; 0 = none.
  final double reeds;

  /// The water runs out into the page over this much.
  final double fade;
}

class LakeView extends StatefulWidget {
  const LakeView({
    super.key,
    required this.look,
    required this.light,
    required this.frame,
    required this.time,
    required this.land,
    this.path = const SkyPath(),
    required this.page,
  });

  final LakeLook look;
  final ValueListenable<SkyLight> light;
  final Listenable frame;
  final double Function() time;

  /// Height of the water; the horizon is above it.
  final double land;
  final SkyPath path;

  /// The page's own colour.
  final Color page;

  @override
  State<LakeView> createState() => _LakeViewState();
}

class _LakeViewState extends State<LakeView> {
  final _shore = _Shore();

  @override
  void dispose() {
    _shore.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _shore.sharp = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            painter: _LakePainter(
              shore: _shore,
              look: widget.look,
              light: widget.light,
              time: widget.time,
              land: widget.land,
              path: widget.path,
              repaint: Listenable.merge([widget.frame, widget.light]),
            ),
          ),
        ),
        RepaintBoundary(
          child: CustomPaint(painter: _BankPainter(look: widget.look, light: widget.light, page: widget.page)),
        ),
      ],
    );
  }
}

/// The far shore as a picture: hills, firs and the village, [tall] px high, standing on the horizon.
class _Shore {
  static const tall = 96.0;

  /// Room at the sides, so the waves never show an edge.
  static const side = 10.0;

  double sharp = 2;
  ui.Image? image;
  Object? _key;

  /// The lit windows, x in px.
  List<double> lit = const [];

  void show(SkyLight l, double width, LakeLook look) {
    final key = (l, width, look, sharp);
    if (key == _key) return;
    _key = key;
    final size = Size(width + 2 * side, tall);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(sharp);
    paintFarHills(canvas, l, size, tall - 2);
    paintFirs(canvas, l, size.width, tall - 5);
    final windows = paintVillage(
      canvas,
      l,
      from: side + width * look.from,
      to: side + width - look.right,
      ground: (_) => tall,
      scale: look.scale,
      seed: look.seed,
    );
    lit = [for (final at in windows) at.dx - side];
    final picture = recorder.endRecording();
    image?.dispose();
    image = picture.toImageSync((size.width * sharp).ceil(), (tall * sharp).ceil());
    picture.dispose();
  }

  void dispose() {
    image?.dispose();
    image = null;
    _key = null;
  }
}

class _LakePainter extends CustomPainter {
  _LakePainter({
    required this.shore,
    required this.look,
    required this.light,
    required this.time,
    required this.land,
    required this.path,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final _Shore shore;
  final LakeLook look;
  final ValueListenable<SkyLight> light;
  final double Function() time;
  final double land;
  final SkyPath path;

  @override
  void paint(Canvas canvas, Size size) {
    final l = light.value;
    final w = size.width;
    final hz = size.height - land;
    final now = time() % 1000;
    shore.show(l, w, look);
    final image = shore.image!;
    final sharp = shore.sharp;
    const tall = _Shore.tall;
    const side = _Shore.side;
    final wide = w + 2 * side;
    final picture = Paint()
      ..isAntiAlias = false
      ..filterQuality = FilterQuality.low;

    // The sky upside down.
    final water = Rect.fromLTRB(0, hz, w, size.height);
    canvas.drawRect(
      water,
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, hz), Offset(0, size.height), [
          l.tint(const Color(0xFF38366C), const Color(0xFFE88850), const Color(0xFF8EC0D4)),
          l.tint(const Color(0xFF14183A), const Color(0xFF4A2C5C), const Color(0xFF2A6C9C)),
        ]),
    );
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, wide * sharp, tall * sharp),
      Rect.fromLTWH(-side, hz - tall, wide, tall),
      picture,
    );

    canvas.save();
    canvas.clipRect(water);
    // The shore upside down, row by row, moved by the waves.
    const row = 2.0;
    final rows = (math.min(land * look.squeeze, tall) / row).floor();
    canvas.save();
    canvas.translate(0, hz);
    canvas.scale(1, -1 / look.squeeze);
    for (var i = 0; i < rows; i++) {
      final up = i * row;
      final y = up / look.squeeze;
      final wave = math.sin(y * 0.9 + now * 1.7) * (0.4 + y * 0.018) + math.sin(y * 0.37 + 2 + now * 0.9) * (0.3 + y * 0.02);
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, (tall - up - row) * sharp, wide * sharp, row * sharp),
        Rect.fromLTWH(wave - side, -up - row, wide, row + 0.4),
        picture,
      );
    }
    canvas.restore();

    // Deeper and darker towards us.
    canvas.drawRect(
      water,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, hz),
          Offset(0, size.height),
          [
            l.tint(const Color(0xFF0A1432), const Color(0xFF3A2850), const Color(0xFF3E7E9A)).withValues(alpha: 0.16),
            l.tint(const Color(0xFF0A1638), const Color(0xFF3A2C5A), const Color(0xFF3A86A6)).withValues(alpha: 0.52),
            l.tint(const Color(0xFF081430), const Color(0xFF2A2450), const Color(0xFF2E6E90)).withValues(alpha: 0.86),
          ],
          const [0, 0.5, 1],
        ),
    );

    // Lamplight running down from the windows.
    if (l.lamps > 0.1) {
      final streaks = [
        for (final long in const [22.0, 36.0, 52.0])
          (
            math.min(long, land * 0.8),
            Paint()
              ..blendMode = BlendMode.plus
              ..shader = ui.Gradient.linear(
                Offset(0, hz),
                Offset(0, hz + math.min(long, land * 0.8)),
                [const Color(0xFFFFAA46).withValues(alpha: 0.20 * math.min(1.0, l.lamps)), const Color(0x00FF963C)],
              ),
          ),
      ];
      for (final (i, x) in shore.lit.indexed) {
        final (long, paint) = streaks[i % 3];
        canvas.drawRect(Rect.fromLTWH(x - 1.4 + 0.8 * math.sin(now * 1.3 + i), hz, 2.8, long), paint);
      }
    }

    // The path of the sun or the moon on the water, and small waves.
    final sun = l.sun(w, hz, path);
    final moon = l.moon(w, hz, path);
    final sunny = sun.dy < hz && (l.day > 0.3 || l.glow > 0.3);
    final up = sunny || moon.dy < hz;
    final body = sunny ? sun : moon;
    final shine = (sunny ? 0.50 : 0.42 * (1 - l.day)) * (1 - 0.9 * l.storm);
    final spark = sunny ? mixColor(const Color(0xFFFFFBE0), const Color(0xFFFFC890), l.glow) : const Color(0xFFFFF0C8);
    final count = (40 + land * 0.35).round();
    if (up && shine > 0.02) {
      for (var i = 0; i < count; i++) {
        final t = scatter(i, 311);
        final long = (7 + 20 * t) * (0.4 + scatter(i, 312));
        final twinkle = 0.65 + 0.35 * math.sin(now * (1.2 + scatter(i, 314) * 2) + i);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(body.dx + (scatter(i, 313) - 0.5) * (20 + 90 * t) + 2 * math.sin(now * 0.7 + i), hz + 3 + t * land),
            width: long,
            height: 1.6,
          ),
          Paint()..color = spark.withValues(alpha: shine * (1 - t * 0.7) * twinkle),
        );
      }
    }
    final ripple = Paint()..color = const Color(0xFFA8C8FF).withValues(alpha: 0.12 + 0.08 * l.storm);
    for (var i = 0; i < count; i++) {
      final t = scatter(i, 321);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(scatter(i, 322) * w + 7 * math.sin(now * 0.25 + i * 1.7), hz + t * land),
          width: 20 + 48 * t,
          height: 1.4,
        ),
        ripple,
      );
    }
    canvas.restore();
    canvas.drawRect(Rect.fromLTWH(0, hz - 0.4, w, 0.8), Paint()..color = const Color(0x4DD2E1FF));
  }

  @override
  bool shouldRepaint(_LakePainter old) => old.look != look || old.land != land || old.path != path || old.time != time;
}

/// What stands on our side: reeds, a pier with a lamp, and the end of the water.
class _BankPainter extends CustomPainter {
  _BankPainter({required this.look, required this.light, required this.page}) : super(repaint: light);

  final LakeLook look;
  final ValueListenable<SkyLight> light;
  final Color page;

  @override
  void paint(Canvas canvas, Size size) {
    final l = light.value;
    final h = size.height;
    if (look.pier) paintPier(canvas, l, Offset(size.width - 124, h - 47), size.width);
    if (look.reeds > 0) paintReeds(canvas, l, Offset(4, h - 5), look.reeds > 50 ? 9 : 7, look.reeds);
    if (look.fade <= 0) return;
    final end = Rect.fromLTRB(0, h - look.fade, size.width, h);
    canvas.drawRect(
      end,
      Paint()..shader = ui.Gradient.linear(end.topLeft, end.bottomLeft, [page.withValues(alpha: 0), page]),
    );
  }

  @override
  bool shouldRepaint(_BankPainter old) => old.look != look || old.page != page;
}

/// [n] reeds from [at] to the right, some with a brown head.
void paintReeds(Canvas canvas, SkyLight l, Offset at, int n, double tall) {
  final blade = Paint()
    ..color = l.tint(const Color(0xFF1E4A4A), const Color(0xFF4A4A48), const Color(0xFF3E8A50))
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 2;
  final head = Paint()..color = l.tint(const Color(0xFF7A4A38), const Color(0xFF90563C), const Color(0xFF8A5434));
  for (var i = 0; i < n; i++) {
    final x = at.dx + i * 4.6 + 3 * scatter(i, 8);
    final h = tall * (0.55 + 0.6 * scatter(i, 9));
    final bend = (scatter(i, 10) - 0.35) * 20;
    canvas.drawPath(
      Path()
        ..moveTo(x, at.dy)
        ..quadraticBezierTo(x, at.dy - h * 0.6, x + bend, at.dy - h),
      blade,
    );
    if (i % 3 != 1) continue;
    canvas.save();
    canvas.translate(x + bend * 0.86, at.dy - h * 0.9);
    canvas.rotate(bend / 80);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-2.1, -11, 4.2, 13), const Radius.circular(2)), head);
    canvas.restore();
  }
}

/// A pier from [at] to [end], with a lamp on its first post.
void paintPier(Canvas canvas, SkyLight l, Offset at, double end) {
  Color wood(Color c) => l.tint(mixColor(c, const Color(0xFF101A38), 0.42), mixColor(c, const Color(0xFF5A2A40), 0.25), c);
  for (final (dx, long) in const [(22.0, 34.0), (66.0, 30.0), (110.0, 26.0)]) {
    final post = Rect.fromLTWH(at.dx + dx, at.dy - 13, 6, long);
    canvas.drawRect(
      post,
      Paint()
        ..shader = ui.Gradient.linear(post.topLeft, post.topRight, [wood(const Color(0xFF9A7050)), wood(const Color(0xFF4A3022))]),
    );
  }
  final board = Paint()
    ..shader = ui.Gradient.linear(at, at + const Offset(0, 8), [wood(const Color(0xFFC89868)), wood(const Color(0xFF7A5236))]);
  for (var x = at.dx; x < end; x += 10) {
    canvas.drawRect(Rect.fromLTWH(x, at.dy, 9, 7), board);
  }
  paintLamp(canvas, l, at + const Offset(25, -22), 30, wood(const Color(0xFF4A3022)));
}

/// A small lantern around [at], shining from dusk to dawn.
void paintLamp(Canvas canvas, SkyLight l, Offset at, double glow, Color wood) {
  if (l.lamps > 0.1) paintGlow(canvas, at, glow, const Color(0xFFFFB850), 0.6 * math.min(1.0, l.lamps));
  canvas.drawRRect(
    RRect.fromRectAndRadius(Rect.fromCenter(center: at + const Offset(0, -0.5), width: 7, height: 9), const Radius.circular(2)),
    Paint()..color = const Color(0xFFFFE7A0),
  );
  final frame = Paint()..color = wood;
  canvas.drawRect(Rect.fromLTWH(at.dx - 4.5, at.dy - 7, 9, 2.2), frame);
  canvas.drawRect(Rect.fromLTWH(at.dx - 4.5, at.dy + 3.5, 9, 2.4), frame);
}

/// On Lake 2 the brain of Today sits in a rowboat. The boat comes in with the picture and picks it up;
/// on the other two the brain ([child]) stands where it always does.
class RowboatSeat extends StatefulWidget {
  const RowboatSeat({super.key, required this.pages, required this.page, required this.child});

  final PageController pages;

  /// The page with the boat.
  final int page;
  final Widget child;

  @override
  State<RowboatSeat> createState() => _RowboatSeatState();
}

class _RowboatSeatState extends State<RowboatSeat> with GameLoop<RowboatSeat> {
  bool _near = false;

  @override
  void initState() {
    super.initState();
    widget.pages.addListener(_look);
  }

  /// How far away the boat is, in pages.
  double get _away {
    final p = widget.pages;
    final at = p.hasClients && p.position.hasContentDimensions ? p.page ?? p.initialPage.toDouble() : p.initialPage.toDouble();
    return (widget.page - at).abs();
  }

  void _look() {
    final near = _away < 1;
    if (near != _near && mounted) setState(() => _near = near);
    if (near && TickerMode.valuesOf(context).enabled) wake();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _near = _away < 1;
    if (_near && TickerMode.valuesOf(context).enabled) {
      wake();
    } else {
      rest();
    }
  }

  @override
  bool step(double dt) => false;

  @override
  void dispose() {
    widget.pages.removeListener(_look);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_near) return widget.child;
    final width = MediaQuery.sizeOf(context).width;
    return AnimatedBuilder(
      animation: Listenable.merge([widget.pages, frame]),
      child: widget.child,
      builder: (context, child) {
        final away = _away.clamp(0.0, 1.0);
        final sits = 1 - away;
        final light = SkyLight.now();
        final rock = still ? 0.0 : math.sin(time * 1.3) * 0.035;
        final bob = still ? 0.0 : math.sin(time * 1.7 + 1) * 1.4;
        // The brain gets a little smaller to fit in.
        return CustomPaint(
          painter: _BoatPainter(light: light, away: away * width, rock: rock, bob: bob, front: false),
          foregroundPainter: _BoatPainter(light: light, away: away * width, rock: rock, bob: bob, front: true),
          child: Transform.translate(
            offset: Offset(0, bob * sits),
            child: Transform.rotate(angle: rock * sits, child: Transform.scale(scale: 1 - 0.24 * sits, child: child)),
          ),
        );
      },
    );
  }
}

class _BoatPainter extends CustomPainter {
  _BoatPainter({required this.light, required this.away, required this.rock, required this.bob, required this.front});

  final SkyLight light;
  final double away;
  final double rock;
  final double bob;

  /// The side in front of the brain, or what is behind it.
  final bool front;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2 + away, size.height - 11);
    Color wood(Color c) => light.tint(mixColor(c, const Color(0xFF101A38), 0.18), mixColor(c, const Color(0xFF5A2A40), 0.15), c);
    if (!front) {
      canvas.drawOval(const Rect.fromLTRB(-46, 10, 46, 20), Paint()..color = const Color(0x59060A1E));
      canvas.translate(0, bob);
      canvas.rotate(rock);
      canvas.drawOval(const Rect.fromLTRB(-42, -9, 42, 3), Paint()..color = wood(const Color(0xFF4A2E24)));
      canvas.drawLine(
        const Offset(-41, -6),
        const Offset(-41, -34),
        Paint()
          ..color = wood(const Color(0xFF5A3A2A))
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 2,
      );
      paintLamp(canvas, light, const Offset(-41, -28), 34, wood(const Color(0xFF5A3A2A)));
      canvas.restore();
      return;
    }
    canvas.save();
    canvas.translate(0, bob);
    canvas.rotate(rock);
    canvas.drawPath(
      Path()
        ..moveTo(-46, -7)
        ..quadraticBezierTo(0, 8, 46, -7)
        ..quadraticBezierTo(40, 13, 24, 15)
        ..lineTo(-24, 15)
        ..quadraticBezierTo(-40, 13, -46, -7),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, -6),
          const Offset(0, 16),
          [wood(const Color(0xFFC08452)), wood(const Color(0xFF8E5A38)), wood(const Color(0xFF50301F))],
          const [0, 0.5, 1],
        ),
    );
    final line = Paint()
      ..color = wood(const Color(0xFFE4B078))
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2;
    canvas.drawPath(
      Path()
        ..moveTo(-46, -7)
        ..quadraticBezierTo(0, 8, 46, -7),
      line,
    );
    canvas.drawPath(
      Path()
        ..moveTo(-40, 4)
        ..quadraticBezierTo(0, 14, 40, 4),
      line
        ..color = const Color(0x8028140E)
        ..strokeWidth = 1,
    );
    canvas.restore();
    line.color = const Color(0x80DCE8FF);
    for (var k = 0; k < 2; k++) {
      canvas.drawArc(
        Rect.fromCenter(center: Offset(0, 16 + k * 3.0), width: 2 * (38 + k * 13.0), height: 2 * (3 + k * 2.0)),
        0.15,
        math.pi - 0.3,
        false,
        line,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BoatPainter old) => old.away != away || old.rock != rock || old.bob != bob || old.light != light;
}
