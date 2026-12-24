import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../habits/garden_scene.dart';
import '../play/game_scene.dart';
import '../today/sky_scene.dart';

/// What stands under the sky on the pages of Your week: beds in the garden and paper lanterns, one
/// for each finished task. The village and the mountains come from Today and Stats.

/// The week's plants side by side, on the garden's lawn in front of the fence.
class WeekBedsPainter extends CustomPainter {
  WeekBedsPainter({
    required this.plants,
    required this.tags,
    required this.light,
    required this.land,
    required this.time,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final List<Plant> plants;

  /// Icon and streak of each.
  final List<(IconData, int)> tags;
  final ValueListenable<SkyLight> light;
  final double land;
  final double Function() time;

  late final _painters = [
    for (final (i, p) in plants.indexed)
      PlantPainter(plant: p, index: i, light: light, time: time, repaint: light),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final n = plants.length;
    final grown = 1 - math.exp(-time() * 1.4); // they grow as the page opens
    final scale = (size.width / math.max(1, n) / 82).clamp(0.7, 1.2);
    for (var i = 0; i < n; i++) {
      final foot = Offset(
        size.width * (i + 0.5) / n,
        size.height - land + math.min(land - 40, 34 + 78 * scale) + (i.isOdd ? 8 : 0),
      );
      plants[i].show(tags[i].$2, grown);
      LawnPainter.paintBed(canvas, light.value, foot, scale, tags[i], i);
      _painters[i].paintAt(canvas, foot, scale);
    }
  }

  @override
  bool shouldRepaint(WeekBedsPainter old) => true; // only built again when the plants change
}

/// Paper lanterns rising from the village, one per finished task (a sky full of them at [most]).
class LanternsPainter extends CustomPainter {
  LanternsPainter({required this.count, required this.top, required this.land, required this.time, required Listenable repaint})
      : super(repaint: repaint);

  final int count;

  /// They stay below this, clear of the words, px.
  final double top;
  final double land;
  final double Function() time;

  static const most = 40;

  @override
  void paint(Canvas canvas, Size size) {
    final now = time() % 1000;
    final low = size.height - land - 46;
    final room = math.max(40.0, low - top);
    // Far (small) ones first.
    for (var i = math.min(count, most) - 1; i >= 0; i--) {
      final near = 1 - i / most;
      final r = 5 + 8 * near * near;
      // They rise to their place, one after the other.
      final up = 1 - math.exp(-math.max(0.0, now - i * 0.07) * 1.1);
      final home = Offset(
        size.width * (0.08 + 0.84 * scatter(i, 61)) + 5 * math.sin(now * 0.4 + i * 1.7),
        top + r * 2 + (room - r * 2) * scatter(i, 62) + 4 * math.sin(now * 0.55 + i * 2.3),
      );
      final start = Offset(size.width * (0.45 + 0.5 * scatter(i, 63)), size.height - land);
      _lantern(canvas, Offset.lerp(start, home, up)!, r, 0.86 + 0.14 * math.sin(now * 5 + i * 2.1), 0.10 * math.sin(now * 0.7 + i));
    }
  }

  void _lantern(Canvas canvas, Offset at, double r, double flame, double lean) {
    paintGlow(canvas, at, r * 3.6, const Color(0xFFFF9A3C), 0.42 * flame);
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(lean);
    canvas.scale(r);
    final paper = Path()
      ..moveTo(-0.62, 1.15)
      ..cubicTo(-0.95, 0.4, -1.05, -0.5, -0.72, -0.98)
      ..quadraticBezierTo(0, -1.32, 0.72, -0.98)
      ..cubicTo(1.05, -0.5, 0.95, 0.4, 0.62, 1.15)
      ..close();
    canvas.drawPath(
      paper,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(0, 0.75),
          2.1,
          [
            Color.lerp(const Color(0xFFFFC060), const Color(0xFFFFF2C0), flame)!,
            const Color(0xFFFFA648),
            const Color(0xFFC4502C),
          ],
          const [0, 0.45, 1],
        ),
    );
    // The folds of the paper and the ring at its foot.
    final fold = Paint()
      ..color = const Color(0x40803018)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.06;
    for (final x in const [-0.36, 0.0, 0.36]) {
      canvas.drawLine(Offset(x * 0.8, 1.15), Offset(x * 1.5, -1.05), fold);
    }
    canvas.drawOval(const Rect.fromLTRB(-0.62, 1.02, 0.62, 1.28), Paint()..color = const Color(0xFF6A2A18));
    canvas.drawOval(const Rect.fromLTRB(-0.40, 1.06, 0.40, 1.22), Paint()..color = const Color(0xFFFFF0B0));
    canvas.restore();
  }

  @override
  bool shouldRepaint(LanternsPainter old) => old.count != count || old.top != top || old.land != land;
}
