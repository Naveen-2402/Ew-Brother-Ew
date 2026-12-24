import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../domain/sky.dart';
import '../today/sky_scene.dart';
import 'sky_now.dart';

const _gold = Color(0xFFE8C878);

/// Look two: the whole sky at once, drawn in gold like an old sea chart. It is held overhead, so
/// east is on the left.
class ChartFrame {
  const ChartFrame(this.middle, this.radius);

  /// The biggest disc between [top] and [bottom] on a screen of [size].
  factory ChartFrame.fit(Size size, double top, double bottom) {
    final room = math.max(120.0, bottom - top);
    return ChartFrame(Offset(size.width / 2, top + room / 2), math.max(60.0, math.min(size.width / 2, room / 2) - 32));
  }

  final Offset middle;
  final double radius;

  Offset? place(Vec v) {
    if (v.z < 0) return null;
    final r = radius * (1 - v.height / 90);
    final a = v.compass * math.pi / 180;
    return middle - Offset(r * math.sin(a), r * math.cos(a));
  }
}

class StarChartPainter extends CustomPainter {
  StarChartPainter({required this.now, required this.frame, required this.words, required this.chosen});

  final SkyNow now;
  final ChartFrame frame;
  final SkyWords words;
  final Object? chosen;

  @override
  void paint(Canvas canvas, Size size) {
    final m = frame.middle;
    final r = frame.radius;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = ui.Gradient.radial(m, size.longestSide * 0.62, const [Color(0xFF1C2B5E), Color(0xFF0A1030)]),
    );
    final speck = Paint();
    for (var i = 0; i < 260; i++) {
      speck.color = _gold.withValues(alpha: 0.05 + 0.10 * scatter(i, 3));
      canvas.drawRect(Rect.fromLTWH(scatter(i, 1) * size.width, scatter(i, 2) * size.height, 1.2, 1.2), speck);
    }

    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: m, radius: r)));
    canvas.drawRect(
      Rect.fromCircle(center: m, radius: r),
      Paint()
        ..shader = ui.Gradient.radial(m, r, const [Color(0xFF26397A), Color(0xFF14204E), Color(0xFF0E173C)], const [0, 0.8, 1]),
    );
    final web = Paint()
      ..color = _gold.withValues(alpha: 0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7;
    canvas.drawCircle(m, r / 3, web);
    canvas.drawCircle(m, r * 2 / 3, web);
    for (var i = 0; i < 12; i++) {
      canvas.drawLine(m, m + Offset.fromDirection(i * math.pi / 6, r), web);
    }
    _sky(canvas);
    canvas.restore();
    _ring(canvas, size);
  }

  void _sky(Canvas canvas) {
    final line = Paint()..strokeWidth = 1;
    for (final (i, h) in now.map.houses.indexed) {
      final picked = chosen is Constellation && (chosen! as Constellation).id == h.id;
      line.color = picked ? const Color(0xFFFFF0C0) : _gold.withValues(alpha: const [0.80, 0.50, 0.26][h.rank - 1]);
      for (final l in now.lines[i]) {
        for (var k = 1; k < l.length; k++) {
          final a = frame.place(l[k - 1]);
          final b = frame.place(l[k]);
          if (a != null && b != null) canvas.drawLine(a, b, line);
        }
      }
    }
    final faint = <double>[];
    final dot = Paint();
    for (var i = now.stars.length - 1; i >= 0; i--) {
      final s = now.map.stars[i];
      if (s.mag > 5) continue;
      final p = frame.place(now.stars[i]);
      if (p == null) continue;
      if (s.mag > 3.4) {
        faint
          ..add(p.dx)
          ..add(p.dy);
      } else {
        canvas.drawCircle(p, math.max(0.9, 2.3 - 0.48 * s.mag), dot..color = Color.lerp(starTones[s.tone], const Color(0xFFFFF4D0), 0.5)!);
      }
    }
    canvas.drawRawPoints(
      ui.PointMode.points,
      Float32List.fromList(faint),
      Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1
        ..color = const Color(0x8CFFF0C8),
    );
    final taken = <Rect>[];
    for (final w in now.up) {
      final v = now.wanderers[w]!;
      final p = frame.place(v);
      if (p == null) continue;
      if (w == Wanderer.moon) {
        paintMoon(canvas, p, 8.5, now.phase.lit, screenAngle(v, now.wanderers[Wanderer.sun]!, frame.place));
      } else {
        canvas.drawCircle(p, wandererSize(w) * 0.85, dot..color = wandererTones[w]!);
      }
      // Kept inside the disc.
      final left = p.dx > frame.middle.dx + frame.radius * 0.55;
      words.paint(
        canvas,
        w.label,
        p + Offset(left ? 0 : (w == Wanderer.moon ? 12 : 7), left ? 14 : 1),
        size: 10,
        weight: 700,
        color: wandererTones[w]!,
        centred: left,
        taken: taken,
      );
    }
    for (final (i, h) in now.map.houses.indexed) {
      final picked = chosen is Constellation && (chosen! as Constellation).id == h.id;
      if (h.rank > 1 && !picked) continue;
      final v = now.middles[i];
      final p = v.height < 8 ? null : frame.place(v);
      if (p != null) words.paint(canvas, h.name, p + const Offset(0, 11), size: 8.5, color: const Color(0xFFF4D68C), centred: true, taken: taken);
    }
    final it = chosen;
    if (it != null && it is! Constellation) {
      final p = frame.place(now.whereabouts(it));
      if (p != null) {
        canvas.drawCircle(
          p,
          it == Wanderer.moon ? 14 : 10,
          Paint()
            ..color = const Color(0xFFA6E38E)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
      }
    }
  }

  void _ring(Canvas canvas, Size size) {
    final m = frame.middle;
    final r = frame.radius;
    final gold = Paint()
      ..color = _gold
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(m, r + 2, gold..strokeWidth = 2.2);
    canvas.drawCircle(m, r + 27, gold);
    canvas.drawCircle(m, r + 22, gold..strokeWidth = 1);
    for (var i = 0; i < 72; i++) {
      final a = i * math.pi / 36;
      canvas.drawLine(m + Offset.fromDirection(a, r + 2), m + Offset.fromDirection(a, r + (i % 6 == 0 ? 12 : 7)), gold);
    }
    for (final (i, name) in const ['N', 'E', 'S', 'W'].indexed) {
      final at = m - Offset(math.sin(i * math.pi / 2), math.cos(i * math.pi / 2)) * (r + 13);
      canvas.drawCircle(at, 9, Paint()..color = const Color(0xFF101A44));
      words.paint(canvas, name, at, size: 13, weight: 760, color: _gold, centred: true);
    }
    // Flourishes in the corners.
    final curl = Paint()
      ..color = _gold.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    for (final (sx, sy) in const [(-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)]) {
      canvas.save();
      canvas.translate(m.dx + sx * (size.width / 2 - 14), m.dy + sy * (r + 24));
      canvas.scale(-sx, -sy);
      for (final (x, y, c) in const [(34.0, 6.0, 5.0), (24.0, 14.0, 3.0), (12.0, 22.0, 2.5)]) {
        canvas.drawPath(
          Path()
            ..moveTo(0, 0)
            ..cubicTo(x * 0.4, 0, x, y * 0.3, x, y)
            ..arcTo(Rect.fromCircle(center: Offset(x - c, y), radius: c), 0, 4, false),
          curl,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(StarChartPainter old) =>
      old.now != now || old.chosen != chosen || old.frame.radius != frame.radius || old.frame.middle != frame.middle;
}
