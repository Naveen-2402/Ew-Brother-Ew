import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'game_scene.dart';

/// The Play tab as a village at night: a path winds past one place per game, and stars light the
/// windows. The land and the places (shaders/village_map.frag, village_place.frag) are one still
/// picture; smoke, firelight and fireflies are drawn over it.

/// How many places there are, in the order of uKind in village_place.frag.
const villagePlaces = 8;

/// How lit a place is (0 to 1) with [earned] of the [full] stars that light all of it. The first
/// star already lights something, and early ones count most.
double villageLight(int earned, int full) => earned <= 0 ? 0 : 0.12 + 0.88 * math.sqrt(math.min(1, earned / full));

/// Where everything stands, in px.
class VillageLayout {
  /// [top]: height of the status bar. [text]: the text scale, for taller rows.
  VillageLayout({required this.width, required double top, required double text}) {
    unit = math.min(width, 480) / 360;
    head = top + 132 * math.max(unit, text);
    row = math.max(172 * text, 160 * unit);
    swing = width * 0.24;
    river = head + 5 * row + 4;
    height = head + villagePlaces * row + 28;
  }

  final double width;
  late final double unit;

  /// Where the sky ends.
  late final double head;
  late final double row;
  late final double swing;
  late final double river;
  late final double height;

  double get scale => 62 * unit;

  bool left(int place) => place.isEven;

  /// The middle of a place.
  Offset at(int place) => Offset(width / 2 + (left(place) ? -swing : swing), head + (place + 0.42) * row);

  /// The sign across the path from it.
  Rect sign(int place) {
    final gap = scale * 1.24;
    final w = math.min(340.0, width / 2 + swing - gap - 12);
    final y = head + place * row;
    return left(place) ? Rect.fromLTWH(at(place).dx + gap, y, w, row) : Rect.fromLTWH(at(place).dx - gap - w, y, w, row);
  }
}

class VillagePainter extends CustomPainter {
  VillagePainter({required this.layout, required this.lights, required this.map, required this.place});

  final VillageLayout layout;

  /// 0 to 1 per place.
  final List<double> lights;
  final ui.FragmentShader? map;
  final ui.FragmentShader? place;

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout;
    final m = map;
    final s = place;
    if (m != null) {
      // The order of the uniforms in the shader file.
      m
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, l.head)
        ..setFloat(3, l.row)
        ..setFloat(4, l.unit)
        ..setFloat(5, l.swing)
        ..setFloat(6, l.river);
      canvas.drawRect(Offset.zero & size, Paint()..shader = m);
    } else {
      canvas.drawRect(
        Rect.fromLTRB(0, 0, size.width, l.head),
        Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, l.head), const [Color(0xFF060A1C), Color(0xFF2A2C50)]),
      );
      canvas.drawRect(Rect.fromLTRB(0, l.head, size.width, size.height), Paint()..color = const Color(0xFF14272A));
      canvas.drawRect(Rect.fromLTRB(0, l.river - 18, size.width, l.river + 18), Paint()..color = const Color(0xFF123350));
      final path = Path()..moveTo(size.width / 2, l.head);
      for (var i = 0; i < villagePlaces; i++) {
        final door = l.at(i) + Offset(0, l.scale * 0.8);
        path.quadraticBezierTo(size.width / 2, door.dy - l.row * 0.35, door.dx, door.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFF6A6470)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 24 * l.unit,
      );
    }
    for (var i = 0; i < villagePlaces; i++) {
      final at = l.at(i);
      canvas.save();
      canvas.translate(at.dx, at.dy);
      if (s != null) {
        s
          ..setFloat(0, l.scale)
          ..setFloat(1, i.toDouble())
          ..setFloat(2, lights[i]);
        canvas.drawRect(Rect.fromLTRB(-l.scale * 1.25, -l.scale * 1.35, l.scale * 1.25, l.scale * 1.25), Paint()..shader = s);
      } else {
        final k = l.scale;
        canvas.drawRect(Rect.fromLTRB(-k * 0.5, -k * 0.1, k * 0.5, k * 0.8), Paint()..color = const Color(0xFF7A6A66));
        canvas.drawPath(Path()..addPolygon([Offset(-k * 0.65, -k * 0.1), Offset(0, -k * 0.8), Offset(k * 0.65, -k * 0.1)], true), Paint()..color = const Color(0xFF4E3F5E));
        canvas.drawRect(
          Rect.fromCircle(center: Offset(0, k * 0.3), radius: k * 0.16),
          Paint()..color = Color.lerp(const Color(0xFF1A2236), const Color(0xFFFFC266), lights[i])!,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(VillagePainter old) => false;
}

/// Smoke, firelight and fireflies.
class VillageLifePainter extends CustomPainter {
  VillageLifePainter({required this.layout, required this.lights, required this.time, required Listenable repaint})
      : super(repaint: repaint);

  final VillageLayout layout;
  final List<double> lights;
  final double Function() time;

  /// Chimneys: which place, and where on it.
  static const _chimneys = [(1, Offset(0.31, -0.88)), (3, Offset(0.40, -1.04)), (7, Offset(-0.37, -0.76))];

  /// Things that burn: which place, where, how wide, colour.
  static const _fires = [
    (0, Offset(-0.40, 0.40), 0.55, Color(0xFFFFB050)),
    (3, Offset(0.16, 0.62), 0.85, Color(0xFFFF7A2A)),
    (4, Offset(0, -0.10), 0.70, Color(0xFFFF8A34)),
    (5, Offset(0, -0.31), 0.50, Color(0xFFFFD890)),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final now = time() % 1000;
    final l = layout;
    for (final (place, at, radius, color) in _fires) {
      final lit = lights[place];
      final strength = (0.10 + 0.22 * math.min(1, lit * 2)) * (0.75 + 0.25 * math.sin(now * 5.3 + place) * math.sin(now * 3.1 + place * 2));
      paintGlow(canvas, l.at(place) + at * l.scale, l.scale * radius, color, strength);
    }
    for (final (place, at) in _chimneys) {
      if (lights[place] == 0) continue; // nobody home yet
      final top = l.at(place) + at * l.scale;
      for (var k = 0; k < 7; k++) {
        final t = (now * 0.13 + k / 7) % 1;
        final p = top + Offset((0.10 * math.sin(t * 5 + k) + 0.34 * t * t) * l.scale, -0.95 * t * l.scale);
        final tint = place == 1 ? const Color(0xFF9CE0A8) : const Color(0xFFC8CCE0);
        canvas.drawCircle(
          p,
          l.scale * (0.045 + 0.13 * t),
          Paint()..color = tint.withValues(alpha: 0.20 * math.min(1.0, t * 6) * (1 - t)),
        );
      }
    }
    for (var k = 0; k < 34; k++) {
      final y = l.head + 20 + (size.height - l.head - 40) * ((k + pick(k, 1)) / 34);
      final home = Offset(size.width * (0.06 + 0.88 * pick(k, 2)), y);
      final p = home + Offset(math.sin(now * 0.31 + k * 1.7) * 26, math.sin(now * 0.47 + k * 2.3) * 13) * l.unit;
      final on = math.pow(math.max(0.0, math.sin(now * 0.9 + k * 2.1)), 3).toDouble();
      if (on < 0.02) continue;
      paintGlow(canvas, p, 9 * l.unit, const Color(0xFFE6FF8A), 0.55 * on);
      canvas.drawCircle(p, 1.3 * l.unit, Paint()..color = const Color(0xFFF6FFD0).withValues(alpha: on));
    }
  }

  @override
  bool shouldRepaint(VillageLifePainter old) => true;
}
