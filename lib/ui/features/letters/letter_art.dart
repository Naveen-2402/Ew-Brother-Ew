import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../focus/scene_tools.dart';
import '../today/sky_scene.dart';

/// Drawn pieces of the Letters page: a letter in a bottle, an envelope with a wax seal, a wooden
/// wall and the paper to write on.

const _seals = [Color(0xFFC8384A), Color(0xFF3A6A9A), Color(0xFF4E8A54), Color(0xFF8A5AA0)];
const _papers = [Color(0xFFF0DCC0), Color(0xFFD8E4F0), Color(0xFFF0D0D0), Color(0xFFE2DCEC)];

final _bottle = Path()
  ..moveTo(-34, -11)
  ..quadraticBezierTo(-38, 0, -34, 11)
  ..lineTo(10, 11)
  ..quadraticBezierTo(18, 10, 21, 5)
  ..lineTo(34, 5)
  ..lineTo(34, -5)
  ..lineTo(21, -5)
  ..quadraticBezierTo(18, -10, 10, -11)
  ..close();

/// A letter in a bottle, 76 by 22 px at [scale] 1, lying at [angle]. [seed] picks the ribbon.
void paintBottle(Canvas canvas, Offset at, double scale, double angle, {int seed = 0}) {
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.rotate(angle);
  canvas.scale(scale);
  canvas.save();
  canvas.clipPath(_bottle);
  canvas.drawRect(const Rect.fromLTRB(-40, -14, 40, 14), Paint()..color = const Color(0x5296DCD2));
  canvas.save();
  canvas.rotate(-0.04);
  canvas.drawRRect(
    RRect.fromLTRBR(-29, -6.5, 9, 6.5, const Radius.circular(5)),
    Paint()..shader = ui.Gradient.linear(const Offset(0, -7), const Offset(0, 7), const [Color(0xFFFFF6DC), Color(0xFFD8B888)]),
  );
  canvas.drawRect(const Rect.fromLTRB(-12, -6.5, -8, 6.5), Paint()..color = _seals[seed % _seals.length]);
  canvas.restore();
  canvas.restore();
  final line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  canvas.drawPath(
    _bottle,
    line
      ..color = const Color(0xD9E0FFF6)
      ..strokeWidth = 1.3,
  );
  canvas.drawLine(
    const Offset(-27, -7.5),
    const Offset(4, -7.5),
    line
      ..color = const Color(0xBFFFFFFF)
      ..strokeWidth = 2,
  );
  canvas.drawRRect(RRect.fromLTRBR(33, -4.6, 41, 4.6, const Radius.circular(2)), Paint()..color = const Color(0xFFB8804E));
  canvas.restore();
}

/// An envelope [w] px wide around [at].
void paintEnvelope(Canvas canvas, Offset at, double w, double angle, {int seed = 0}) {
  final paper = _papers[seed % _papers.length];
  final seal = _seals[seed % _seals.length];
  final h = w * 0.64;
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.rotate(angle);
  final body = Rect.fromCenter(center: Offset.zero, width: w, height: h);
  canvas.drawRRect(
    RRect.fromRectAndRadius(body.translate(0, w * 0.03), const Radius.circular(3)),
    Paint()
      ..color = const Color(0x66000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.03),
  );
  canvas.drawRRect(
    RRect.fromRectAndRadius(body, const Radius.circular(2)),
    Paint()
      ..shader = ui.Gradient.linear(body.topLeft, body.bottomLeft, [
        shade(paper, 0.3),
        mixColor(paper, const Color(0xFF5A3020), 0.22),
      ]),
  );
  canvas.drawPath(
    Path()
      ..moveTo(-w / 2, -h / 2)
      ..lineTo(0, h * 0.10)
      ..lineTo(w / 2, -h / 2),
    Paint()
      ..color = const Color(0x595A3228)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1,
  );
  final r = w * 0.13;
  canvas.drawCircle(
    Offset(0, h * 0.10),
    r,
    Paint()..shader = ui.Gradient.radial(Offset(-r * 0.3, h * 0.05), r * 1.4, [shade(seal, 0.35), seal]),
  );
  canvas.restore();
}

/// A wall of [n] boards.
void paintWall(Canvas canvas, Rect r, Color wood, int n, int seed) {
  final tall = r.height / n;
  final grain = Paint()
    ..color = const Color(0x29140808)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.8;
  for (var i = 0; i < n; i++) {
    final y = r.top + tall * i;
    final c = mixColor(wood, const Color(0xFF140A10), 0.10 + 0.22 * scatter(i, seed));
    canvas.drawRect(
      Rect.fromLTRB(r.left, y, r.right, y + tall + 0.5),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, y), Offset(0, y + tall), [
          mixColor(c, const Color(0xFFFFC890), 0.08),
          c,
          mixColor(c, const Color(0xFF000000), 0.55),
        ], const [0, 0.9, 1]),
    );
    for (var k = 0; k < 3; k++) {
      final g = y + tall * (0.2 + 0.25 * k);
      canvas.drawPath(
        Path()
          ..moveTo(r.left, g)
          ..cubicTo(
            r.left + r.width * 0.3,
            g + 5 * (scatter(i, seed + k) - 0.5),
            r.left + r.width * 0.7,
            g - 5 * (scatter(i, seed + k + 4) - 0.5),
            r.right,
            g,
          ),
        grain,
      );
    }
  }
}

const inkBrown = Color(0xFF3A2430);
const fadedInk = Color(0xFF7A5A48);
const _lineSize = 15.5;
const _lineHeight = 1.8;

/// Handwriting-sized words on [LetterPaper]; every line stands on one of its lines.
final letterInk = ewText(_lineSize, 480, color: inkBrown, height: _lineHeight);
const letterStrut = StrutStyle(fontSize: _lineSize, height: _lineHeight, forceStrutHeight: true);

/// A sheet of old paper: [head] on top, [body] on lines, [foot] to the right.
class LetterPaper extends StatelessWidget {
  const LetterPaper({super.key, required this.head, required this.body, required this.foot});

  final String head;
  final Widget body;
  final String foot;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        decoration: const BoxDecoration(
          borderRadius: BorderRadius.all(Radius.circular(6)),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFBF0D8), Color(0xFFEAD4AC)],
          ),
          boxShadow: [BoxShadow(color: Color(0x80000000), blurRadius: 16, offset: Offset(0, 6))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(head, style: ewText(15, 680, color: const Color(0xFF4A2C28), height: 1.3)),
            const SizedBox(height: 6),
            CustomPaint(
              painter: _LinesPainter(MediaQuery.textScalerOf(context).scale(_lineSize) * _lineHeight),
              child: body,
            ),
            const SizedBox(height: 10),
            Text(foot, textAlign: TextAlign.right, style: ewText(13, 560, color: fadedInk)),
          ],
        ),
      );
}

class _LinesPainter extends CustomPainter {
  const _LinesPainter(this.step);

  final double step;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = const Color(0x2978503C)
      ..strokeWidth = 1;
    for (var y = step - 3; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
  }

  @override
  bool shouldRepaint(_LinesPainter old) => old.step != step;
}

/// The night behind a letter being written or read.
class LetterNightPainter extends CustomPainter {
  const LetterNightPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height), const [Color(0xFF121A3E), Color(0xFF2A2450)]),
    );
    final dot = Paint();
    for (var i = 0; i < 90; i++) {
      dot.color = const Color(0xFFDCE8FF).withValues(alpha: 0.12 + 0.35 * scatter(i, 63));
      canvas.drawCircle(Offset(scatter(i, 61) * size.width, scatter(i, 62) * size.height), 0.4 + 0.6 * scatter(i, 64), dot);
    }
    // Lamplight from the upper right.
    final at = Offset(size.width * 0.84, 90);
    final r = math.max(size.width * 0.5, 150.0);
    canvas.drawCircle(
      at,
      r,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.radial(at, r, const [Color(0x38FFE8B0), Color(0x00FFE8B0)]),
    );
  }

  @override
  bool shouldRepaint(LetterNightPainter old) => false;
}
