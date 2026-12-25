import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'sky_scene.dart';

/// The lower half of Today under northern lights: glass cards, and the village by its lake at the end.

/// Curtains of light (shaders/northern_lights.frag), or a plain night.
class LightsPainter extends CustomPainter {
  LightsPainter({required this.shader, required this.time, required this.foot, required Listenable repaint}) : super(repaint: repaint);

  final ui.FragmentShader? shader;
  final double Function() time;

  /// What the bar at the bottom covers.
  final double foot;

  @override
  void paint(Canvas canvas, Size size) {
    final s = shader;
    if (s == null) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(0, size.height),
            const [Color(0x001C1524), Color(0xFF141634), Color(0xFF1C3A4C), Color(0xFF26214F)],
            const [0, 0.06, 0.55, 1],
          ),
      );
      return;
    }
    // The order of the uniforms in the shader file.
    s
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, time() % 1000 + 20)
      ..setFloat(3, size.height - foot);
    canvas.drawRect(Offset.zero & size, Paint()..shader = s);
  }

  @override
  bool shouldRepaint(LightsPainter old) => old.shader != shader || old.foot != foot;
}

/// The village by the lake at the end of the page. The shore is [shore] px below the top.
class ShorePainter extends CustomPainter {
  const ShorePainter();

  static const shore = 82.0;

  /// How much of the picture lies above the bar.
  static const over = 92.0;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final l = SkyLight(22);
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, 0, w, shore + 1));
    paintFarHills(canvas, l, size, shore - 2);
    paintFirs(canvas, l, w, shore - 5);
    canvas.restore();
    final windows = paintVillage(canvas, l, from: w * 0.33, to: w - 6, ground: (_) => shore, scale: 0.8, seed: 4);
    canvas.drawRect(
      Rect.fromLTRB(0, shore, w, h),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, shore),
          Offset(0, math.max(h, shore + 20)),
          const [Color(0xFF2C3A6E), Color(0xFF17224A), Color(0xFF0C1230)],
          const [0, 0.4, 1],
        ),
    );
    final gleam = Paint()
      ..shader = ui.Gradient.linear(const Offset(0, shore), const Offset(0, shore + 40), const [Color(0x59FFB050), Color(0x00FF963C)]);
    for (final at in windows) {
      canvas.drawRect(Rect.fromLTWH(at.dx - 1.4, shore, 2.8, 40), gleam);
    }
    // The green of the sky on the water.
    final glint = Paint();
    for (var i = 0; i < w / 7; i++) {
      final t = scatter(i, 5);
      glint.color = const Color(0xFF78F0C8).withValues(alpha: 0.20 * (1 - t * 0.6));
      canvas.drawOval(
        Rect.fromCenter(center: Offset(scatter(i, 6) * w, shore + 3 + t * (h - shore)), width: 14 + 28 * t, height: 1.6),
        glint,
      );
    }
  }

  @override
  bool shouldRepaint(ShorePainter old) => false;
}

const glassColors = [
  Color(0xFF5AC8FF),
  Color(0xFFFF9ACB),
  Color(0xFF8AE0A0),
  Color(0xFFFFC46A),
  Color(0xFFB49AFF),
  Color(0xFFFF9A84),
];

/// Dark glass, filled with [color] from the left up to [lit].
class GlassPainter extends CustomPainter {
  const GlassPainter({this.color = const Color(0xFFFFFFFF), this.lit = 0});

  final Color color;
  final double lit;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(20));
    canvas.drawRRect(r, Paint()..color = const Color(0x8C12102A));
    if (lit > 0.001) {
      final x = size.width * lit;
      canvas.save();
      canvas.clipRRect(r);
      canvas.drawRect(
        Rect.fromLTWH(0, 0, x, size.height),
        Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(x, 0), [color.withValues(alpha: 0.16), color.withValues(alpha: 0.44)]),
      );
      if (lit < 0.999) canvas.drawRect(Rect.fromLTWH(x - 1, 0, 1.6, size.height), Paint()..color = color.withValues(alpha: 0.95));
      canvas.restore();
    }
    canvas.drawRRect(
      r,
      Paint()
        ..color = const Color(0x33DCF0FF)
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(GlassPainter old) => old.lit != lit || old.color != color;
}
