import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../domain/models.dart';

/// The four pictures an alert can ring with, small, for the row in "New alert". The real ones are
/// drawn and moved by Kotlin AlertArt.kt, because the alert screen opens without the app.
class AlertLookPainter extends CustomPainter {
  const AlertLookPainter(this.look);

  final AlertLook look;

  /// The drawings are 60 by 60, standing in the middle; the sky fills the rest.
  static const _side = 60.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(11)))
      ..scale(size.height / _side);
    final w = size.width * _side / size.height;
    canvas.translate(w / 2 - _side / 2, 0);
    final page = Rect.fromLTRB(_side / 2 - w / 2 - 1, 0, _side / 2 + w / 2 + 1, _side);
    switch (look) {
      case AlertLook.lighthouse:
        _lighthouse(canvas, page);
      case AlertLook.rooster:
        _rooster(canvas, page);
      case AlertLook.owl:
        _owl(canvas, page);
      case AlertLook.lanterns:
        _lanterns(canvas, page);
    }
    canvas.restore();
  }

  static Paint _down(double from, double to, List<Color> colors) => Paint()
    ..shader = ui.Gradient.linear(
      Offset(0, from),
      Offset(0, to),
      colors,
      [for (var i = 0; i < colors.length; i++) i / (colors.length - 1)],
    );

  static void _glow(Canvas canvas, Offset at, double r, Color color) => canvas.drawCircle(
        at,
        r,
        Paint()..shader = ui.Gradient.radial(at, r, [color, color.withValues(alpha: 0)]),
      );

  static Path _shape(List<Offset> points) => Path()..addPolygon(points, true);

  void _lighthouse(Canvas canvas, Rect page) {
    canvas.drawRect(page, _down(0, 50, const [Color(0xFF0C1A3E), Color(0xFF4A6C98)]));
    const lamp = Offset(30, 17);
    for (final (side, y) in const [(-1.0, 21.0), (1.0, 9.0)]) {
      canvas.drawPath(
        _shape([lamp, Offset(30 + side * 46, y - 7), Offset(30 + side * 46, y + 7)]),
        Paint()..shader = ui.Gradient.radial(lamp, 40, const [Color(0xCCFFE296), Color(0x00FFCE78)]),
      );
    }
    canvas.drawPath(
      _shape(const [Offset(14, 54), Offset(20, 45), Offset(40, 44), Offset(48, 54)]),
      Paint()..color = const Color(0xFF3A3850),
    );
    final tower = _shape(const [Offset(26.5, 21), Offset(33.5, 21), Offset(36, 46), Offset(24, 46)]);
    canvas
      ..drawPath(tower, Paint()..color = const Color(0xFFEFE6DC))
      ..save()
      ..clipPath(tower);
    for (final y in const [25.0, 35.0]) {
      canvas.drawRect(Rect.fromLTWH(20, y, 20, 5), Paint()..color = const Color(0xFFC84A4A));
    }
    canvas.restore();
    _glow(canvas, lamp, 13, const Color(0xE6FFD070));
    canvas
      ..drawRect(const Rect.fromLTRB(27, 14, 33, 21), Paint()..color = const Color(0xFFFFF6D4))
      ..drawPath(
        Path()
          ..moveTo(25.5, 14.5)
          ..quadraticBezierTo(30, 5, 34.5, 14.5)
          ..close(),
        Paint()..color = const Color(0xFFB84850),
      );
    for (final (y, color) in const [(48.0, Color(0xFF2E5C88)), (53.0, Color(0xFF17365E))]) {
      final wave = Path()..moveTo(page.left, page.bottom);
      for (var x = page.left; x <= page.right; x += 2) {
        wave.lineTo(x, y - 2.4 * math.sin(x / 5 + y));
      }
      canvas.drawPath(
        wave
          ..lineTo(page.right, page.bottom)
          ..close(),
        Paint()..color = color,
      );
    }
  }

  void _rooster(Canvas canvas, Rect page) {
    canvas.drawRect(page, _down(0, 50, const [Color(0xFF6A4488), Color(0xFFE88078), Color(0xFFFFD890)]));
    const sun = Offset(30, 34);
    final rays = Path();
    for (var i = 0; i < 12; i++) {
      final a = math.pi * (1 + (i + 0.5) / 12);
      rays.addPolygon([sun, sun + Offset.fromDirection(a - 0.07, 70), sun + Offset.fromDirection(a + 0.07, 70)], true);
    }
    canvas
      ..drawPath(rays, Paint()..color = const Color(0x40FFF0B0))
      ..drawCircle(sun, 17, Paint()..color = const Color(0xFFFFE28A))
      ..drawPath(
        _shape([Offset(page.left, 60), const Offset(24, 48), const Offset(36, 48), Offset(page.right, 60)]),
        Paint()..color = const Color(0xFF8A3A46),
      )
      // Tail, body and head, comb, beak.
      ..drawPath(
        Path()
          ..moveTo(27, 40)
          ..cubicTo(20, 36, 13, 34, 14, 22)
          ..cubicTo(18, 24, 24, 28, 28, 36)
          ..close(),
        Paint()..color = const Color(0xFF2E7468),
      )
      ..drawPath(
        Path()
          ..moveTo(22, 36)
          ..cubicTo(23, 47, 36, 48, 38, 40)
          ..cubicTo(40, 32, 38, 28, 40, 21)
          ..cubicTo(39, 16, 33, 17, 33, 22)
          ..cubicTo(32, 30, 28, 34, 22, 36)
          ..close(),
        Paint()..color = const Color(0xFFC85A34),
      )
      ..drawCircle(const Offset(35, 16), 2.2, Paint()..color = const Color(0xFFE23A40))
      ..drawCircle(const Offset(38, 16.4), 1.9, Paint()..color = const Color(0xFFE23A40))
      ..drawPath(
        _shape(const [Offset(39.5, 19), Offset(46, 17), Offset(40, 22.5)]),
        Paint()..color = const Color(0xFFFFC850),
      )
      ..drawCircle(const Offset(37.4, 20.4), 0.9, Paint()..color = const Color(0xFF1A1020));
    final leg = Paint()
      ..color = const Color(0xFFE8A040)
      ..strokeWidth = 1.3;
    canvas
      ..drawLine(const Offset(29, 44), const Offset(29, 49), leg)
      ..drawLine(const Offset(33, 44), const Offset(33, 49), leg);
  }

  void _owl(Canvas canvas, Rect page) {
    canvas
      ..drawRect(page, _down(0, 60, const [Color(0xFF0C1C2C), Color(0xFF1C464C), Color(0xFF0A181E)]))
      ..drawCircle(const Offset(30, 25), 19, Paint()..color = const Color(0xFFEDE7BE));
    final feather = Paint()..color = const Color(0xFF9A7660);
    final edge = Paint()
      ..color = const Color(0x80281822)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6;
    for (final side in const [-1.0, 1.0]) {
      canvas
        ..save()
        ..translate(30, 36)
        ..scale(side, 1);
      for (var k = 3; k >= 0; k--) {
        canvas
          ..save()
          ..rotate(-0.85 + k * 0.32);
        final plume = Path()
          ..moveTo(3, -2)
          ..quadraticBezierTo(14, -6, 25.0 - k * 2, -1)
          ..quadraticBezierTo(14, 4, 3, 3)
          ..close();
        canvas
          ..drawPath(plume, feather)
          ..drawPath(plume, edge)
          ..restore();
      }
      canvas.restore();
    }
    canvas
      ..drawLine(
        Offset(page.left, 53),
        Offset(page.right, 51),
        Paint()
          ..color = const Color(0xFF1E1A1C)
          ..strokeWidth = 5,
      )
      ..drawPath(
        Path()
          ..moveTo(21, 30)
          ..lineTo(22.5, 22)
          ..quadraticBezierTo(30, 27, 37.5, 22)
          ..lineTo(39, 30)
          ..cubicTo(43, 42, 39, 51, 30, 51)
          ..cubicTo(21, 51, 17, 42, 21, 30)
          ..close(),
        Paint()..color = const Color(0xFF6A4E48),
      )
      ..drawOval(const Rect.fromLTRB(25, 38, 35, 50), Paint()..color = const Color(0xFFC8AE94));
    for (final x in const [25.8, 34.2]) {
      canvas
        ..drawCircle(Offset(x, 32), 4.4, Paint()..color = const Color(0xFFFFF0C8))
        ..drawCircle(Offset(x, 32), 3.2, Paint()..color = const Color(0xFFFFC850))
        ..drawCircle(Offset(x, 32), 1.7, Paint()..color = const Color(0xFF1A1020));
    }
    canvas.drawPath(
      _shape(const [Offset(28.6, 34.5), Offset(31.4, 34.5), Offset(30, 38)]),
      Paint()..color = const Color(0xFFF0A850),
    );
  }

  void _lanterns(Canvas canvas, Rect page) {
    canvas.drawRect(page, _down(0, 52, const [Color(0xFF161642), Color(0xFF54407A), Color(0xFFC07478)]));
    for (final (at, r) in const [
      (Offset(9, 14), 1.6),
      (Offset(50, 9), 1.9),
      (Offset(4, 33), 2.2),
      (Offset(55, 30), 2.6),
      (Offset(47, 42), 1.5),
      (Offset(13, 43), 1.4),
      (Offset(18, 5), 1.0),
    ]) {
      _glow(canvas, at, r * 3, const Color(0x99FFA850));
      canvas.drawOval(
        Rect.fromCenter(center: at, width: r * 1.6, height: r * 2.2),
        Paint()..color = const Color(0xFFFFD890),
      );
    }
    canvas.drawRect(
      Rect.fromLTRB(page.left, 52, page.right, page.bottom),
      _down(52, 60, const [Color(0xFF74506E), Color(0xFF2C2A5C)]),
    );
    _glow(canvas, const Offset(30, 30), 28, const Color(0x8CFF9A40));
    canvas.drawPath(
      Path()
        ..moveTo(20, 13)
        ..cubicTo(24, 8, 36, 8, 40, 13)
        ..cubicTo(44, 23, 42, 34, 38, 42)
        ..lineTo(22, 42)
        ..cubicTo(18, 34, 16, 23, 20, 13)
        ..close(),
      _down(9, 42, const [Color(0xFFC25A3E), Color(0xFFF2944A), Color(0xFFFFCE6C), Color(0xFFFFF4C0)]),
    );
    canvas
      ..drawPath(
        Path()
          ..moveTo(23.5, 32)
          ..quadraticBezierTo(25.5, 30, 25.5, 26)
          ..quadraticBezierTo(25.5, 20, 30, 19.5)
          ..quadraticBezierTo(34.5, 20, 34.5, 26)
          ..quadraticBezierTo(34.5, 30, 36.5, 32)
          ..close(),
        Paint()..color = const Color(0xD17A281C),
      )
      ..drawCircle(const Offset(30, 33.4), 1.6, Paint()..color = const Color(0xD17A281C));
  }

  @override
  bool shouldRepaint(AlertLookPainter old) => old.look != look;
}
