import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../../domain/letters.dart';
import '../../core/theme.dart';
import '../play/game_scene.dart';
import '../today/sky_scene.dart';
import 'letter_art.dart';

/// Letters as bottles at sea by night: the further out, the later they come back. One that came
/// back lies on the sand.

const _night = 22.5;

/// Where things are on the page, for its size and the space taken by the system.
class SeaLayout {
  SeaLayout(this.size, this.padding)
      : horizon = math.max(padding.top + 120, size.height * 0.30),
        shore = size.height - padding.bottom - 196;

  final Size size;
  final EdgeInsets padding;

  /// y of the horizon, and of the water's edge.
  final double horizon;
  final double shore;

  SkyPath get path => SkyPath(top: padding.top + 62);
  double get moonX => SkyLight(_night).moon(size.width, horizon, path).dx;

  /// How many bottles fit without hiding each other; the rest is in the list.
  int get room => ((shore - horizon - 92) ~/ 34).clamp(2, 6);

  /// Where the bottle that came back lies.
  Offset get landed => Offset(size.width / 2, shore + 62);

  /// The place and size of a bottle [far] out (0 to 1); [side] -1 left, 1 right.
  ({Offset at, double scale}) spot(double far, double side) {
    final near = shore - 66;
    final deep = horizon + 26;
    return (
      at: Offset(size.width * (0.5 + 0.215 * side), near + (deep - near) * math.pow(far, 0.85)),
      scale: ui.lerpDouble(1.12, 0.3, far)!,
    );
  }
}

/// Spreads bottles that would lie on top of each other. [far] sorted, 0 to 1.
List<double> spread(List<double> far) {
  const gap = 0.17;
  final out = [...far];
  for (var i = 1; i < out.length; i++) {
    out[i] = math.max(out[i], out[i - 1] + gap);
  }
  for (var i = out.length - 1; i >= 0; i--) {
    out[i] = math.min(out[i], 1 - gap * (out.length - 1 - i));
  }
  return out;
}

class SeaScene extends StatefulWidget {
  const SeaScene({
    super.key,
    required this.away,
    required this.back,
    required this.today,
    required this.sent,
    required this.size,
    required this.padding,
    required this.onAway,
    required this.onBack,
  });

  /// Letters on their way.
  final List<Letter> away;

  /// Came back, not opened yet.
  final List<Letter> back;
  final String today;

  /// The letter just sealed: it swims out.
  final int? sent;
  final Size size;
  final EdgeInsets padding;
  final ValueChanged<Letter> onAway;
  final ValueChanged<Letter> onBack;

  @override
  State<SeaScene> createState() => _SeaSceneState();
}

class _SeaSceneState extends State<SeaScene> with GameLoop<SeaScene> {
  @override
  bool step(double dt) => false;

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
  void didUpdateWidget(SeaScene old) {
    super.didUpdateWidget(old);
    if (TickerMode.valuesOf(context).enabled) wake();
  }

  Widget _bottle(SeaLayout sea, Letter l, double far, double side) {
    final spot = sea.spot(far, side);
    return TweenAnimationBuilder<double>(
      key: ValueKey(l.id),
      tween: Tween(begin: l.id == widget.sent && !still ? 0 : 1, end: 1),
      duration: const Duration(milliseconds: 2600),
      curve: Curves.easeInOutCubic,
      builder: (context, t, _) {
        final start = Offset(sea.size.width / 2, sea.shore + 8);
        final at = Offset.lerp(start, spot.at, t)! + Offset(26 * math.sin(t * math.pi) * side, 0);
        final scale = ui.lerpDouble(1.6, spot.scale, t)!;
        final tall = math.max(30.0, 40 * scale);
        return Positioned(
          left: at.dx - 74,
          top: at.dy - tall / 2,
          width: 148,
          child: Semantics(
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => widget.onAway(l),
              child: Column(
                children: [
                  SizedBox(
                    height: tall,
                    width: 148,
                    child: CustomPaint(painter: _FloatPainter(scale: scale, seed: l.id, time: () => time, repaint: frame)),
                  ),
                  SeaTag(text: l.when(widget.today)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final sea = SeaLayout(widget.size, widget.padding);
    final away = [...widget.away]..sort((a, b) => a.far(widget.today).compareTo(b.far(widget.today)));
    // The one just sealed is always among them.
    var shown = away.take(sea.room).toList();
    final sent = away.where((l) => l.id == widget.sent).firstOrNull;
    if (sent != null && !shown.contains(sent)) shown = [...shown.take(sea.room - 1), sent];
    final far = spread([for (final l in shown) l.far(widget.today)]);
    final landed = widget.back.firstOrNull;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: sea.horizon + 20,
          child: SkyScene(
            hour: _night,
            land: 20,
            path: sea.path,
            front: (light, frame, time) => CustomPaint(painter: _FarShorePainter(light)),
          ),
        ),
        RepaintBoundary(
          child: CustomPaint(painter: SeaPainter(sea: sea, time: () => time, repaint: frame)),
        ),
        // The far ones first: near ones may cover them.
        for (var i = shown.length - 1; i >= 0; i--) _bottle(sea, shown[i], far[i], i.isEven ? -1 : 1),
        if (landed != null)
          Positioned(
            left: 16,
            right: 16,
            top: sea.landed.dy - 44,
            child: Semantics(
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onBack(landed),
                child: Column(
                  children: [
                    SizedBox(
                      height: 88,
                      width: double.infinity,
                      child: CustomPaint(painter: _LandedPainter(seed: landed.id, time: () => time, repaint: frame)),
                    ),
                    SeaTag(text: backLabel(widget.back), news: true),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// What the label under a letter that came back says.
String backLabel(List<Letter> back) =>
    back.length > 1 ? '${back.length} came back. Open the first' : 'It came back. Tap to open';

/// A dark label under a letter; green when there is something to do.
class SeaTag extends StatelessWidget {
  const SeaTag({super.key, required this.text, this.news = false});

  final String text;
  final bool news;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: news ? EwColors.dark.good : const Color(0xB80E102C),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: ewText(news ? 13.5 : 12, news ? 700 : 600, color: news ? const Color(0xFF1D2A1E) : EwColors.dark.text),
        ),
      );
}

class _FarShorePainter extends CustomPainter {
  _FarShorePainter(this.light) : super(repaint: light);

  final ValueListenable<SkyLight> light;

  @override
  void paint(Canvas canvas, Size size) => paintFarHills(canvas, light.value, size, size.height - 22);

  @override
  bool shouldRepaint(_FarShorePainter old) => old.light != light;
}

/// The water with the moon on it, and the beach.
class SeaPainter extends CustomPainter {
  SeaPainter({required this.sea, required this.time, super.repaint});

  final SeaLayout sea;
  final double Function() time;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final now = time();
    final hz = sea.horizon;
    final deep = sea.shore + 30 - hz;
    canvas.drawRect(
      Rect.fromLTRB(0, hz, w, h),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, hz),
          Offset(0, h),
          const [Color(0xFF3A4A86), Color(0xFF22346C), Color(0xFF142450), Color(0xFF0E1A3C)],
          const [0, 0.08, 0.5, 1],
        ),
    );
    final moon = sea.moonX;
    final light = Paint();
    for (var i = 0; i < 150; i++) {
      final t = scatter(i, 311);
      final long = (8 + 40 * t) * (0.4 + scatter(i, 312));
      final glint = 0.55 + 0.45 * math.sin(now * (1.2 + scatter(i, 315)) + i);
      light.color = const Color(0xFFFFF0C8).withValues(alpha: 0.44 * (1 - t * 0.75) * glint);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(moon + (scatter(i, 313) - 0.5) * (20 + 140 * t) + 3 * t * math.sin(now * 0.8 + i), hz + 3 + t * deep),
          width: long,
          height: 1.4 + 1.6 * t,
        ),
        light,
      );
    }
    final wave = Paint()..style = PaintingStyle.stroke;
    for (var i = 0; i < 90; i++) {
      final t = scatter(i, 321);
      final x = scatter(i, 322) * w + 8 * t * math.sin(now * 0.5 + i * 1.7);
      final y = hz + t * deep;
      final long = 12 + 50 * t;
      wave
        ..color = const Color(0xFFA8C8FF).withValues(alpha: 0.10 + 0.10 * scatter(i, 323))
        ..strokeWidth = 0.8 + t;
      canvas.drawPath(
        Path()
          ..moveTo(x - long / 2, y)
          ..quadraticBezierTo(x - long / 4, y - 3, x, y)
          ..quadraticBezierTo(x + long / 4, y + 3, x + long / 2, y),
        wave,
      );
    }
    // The wash comes and goes.
    final wash = 5 * math.sin(now * 0.7);
    Path edge(double dy) => Path()
      ..moveTo(0, sea.shore + 12 + dy)
      ..cubicTo(w * 0.25, sea.shore - 22 + dy, w * 0.61, sea.shore + 46 + dy, w, sea.shore + dy);
    canvas.drawPath(
      edge(0)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, sea.shore - 12),
          Offset(0, h),
          const [Color(0xFF8A7490), Color(0xFF6A5876), Color(0xFF3E3450)],
          const [0, 0.3, 1],
        ),
    );
    // Wet sand, then foam.
    canvas.drawPath(
      edge(wash + 4),
      Paint()
        ..color = const Color(0x332A2048)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14,
    );
    canvas.drawPath(
      edge(wash - 3),
      Paint()
        ..color = const Color(0xA6EBF2FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    final grain = Paint();
    for (var i = 0; i < 220; i++) {
      grain.color = (i.isOdd ? const Color(0xFFE8D8E8) : const Color(0xFF2A2038)).withValues(alpha: 0.2);
      canvas.drawRect(
        Rect.fromLTWH(scatter(i, 91) * w, sea.shore + 32 + scatter(i, 92) * (h - sea.shore - 32), 1.3, 1.3),
        grain,
      );
    }
  }

  @override
  bool shouldRepaint(SeaPainter old) => old.sea.size != sea.size || old.sea.padding != sea.padding;
}

/// A bottle on the water, rocking.
class _FloatPainter extends CustomPainter {
  _FloatPainter({required this.scale, required this.seed, required this.time, super.repaint});

  final double scale;
  final int seed;
  final double Function() time;

  @override
  void paint(Canvas canvas, Size size) {
    final now = time() + seed * 1.9;
    final at = size.center(Offset(0, 2.5 * scale * math.sin(now * 1.1)));
    paintGlow(canvas, at, 60 * scale + 14, const Color(0xFFBFE8D8), 0.22);
    paintBottle(canvas, at, scale, (seed.isEven ? -0.13 : 0.13) + 0.05 * math.sin(now * 0.9), seed: seed);
    canvas.drawArc(
      Rect.fromCenter(center: at + Offset(0, 11 * scale), width: 92 * scale, height: 14 * scale),
      0.1,
      math.pi - 0.2,
      false,
      Paint()
        ..color = const Color(0x73DCEBFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_FloatPainter old) => old.scale != scale || old.seed != seed;
}

class _LandedPainter extends CustomPainter {
  _LandedPainter({required this.seed, required this.time, super.repaint});

  final int seed;
  final double Function() time;

  @override
  void paint(Canvas canvas, Size size) {
    final at = size.center(Offset.zero);
    paintGlow(canvas, at, 96, const Color(0xFFFFD890), 0.44 + 0.10 * math.sin(time() * 1.6));
    canvas.drawOval(Rect.fromCenter(center: at + const Offset(2, 22), width: 122, height: 12), Paint()..color = const Color(0x40100A1C));
    paintBottle(canvas, at, 1.7, -0.2, seed: seed);
  }

  @override
  bool shouldRepaint(_LandedPainter old) => old.seed != seed;
}
