import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../domain/library.dart';
import '../../../../domain/puzzles/level_rng.dart';
import '../../../core/theme.dart';
import '../scene_tools.dart';

/// How books look, all drawn in code. The binding comes from the session's id, so a book looks
/// the same everywhere, always; its thickness from the minutes.

const _cloths = [
  Color(0xFF7A2E46), Color(0xFF2C5C57), Color(0xFFB4552D), Color(0xFF33477F), Color(0xFFC08A2B),
  Color(0xFF4E6B34), Color(0xFF5C3A78), Color(0xFF8F2F2A), Color(0xFF1F4E66), Color(0xFFA0486A),
];
const _gilt = Color(0xFFE9C46A);
const _lettering = Color(0xFFF6E3B0);
const paperColor = Color(0xFFF6EDD6);
const inkColor = Color(0xFF4A3550);
const _thread = Color(0xFFB4412F);

/// Seeds for LevelRng, apart from the puzzle games' ids. Never change: every book would look new.
const _bookSeed = 61;
const _inkSeed = 71;

class BookLook {
  factory BookLook(int id) {
    final r = LevelRng(_bookSeed, id);
    return BookLook._(
      cloth: _cloths[r.nextInt(_cloths.length)],
      band: _cloths[r.nextInt(_cloths.length)],
      height: 0.72 + r.nextDouble() * 0.28,
      style: r.nextInt(5),
      motif: r.nextInt(4),
      leans: r.nextInt(9) == 0,
    );
  }

  const BookLook._({
    required this.cloth,
    required this.band,
    required this.height,
    required this.style,
    required this.motif,
    required this.leans,
  });

  final Color cloth;
  final Color band;

  /// Of the shelf's height.
  final double height;
  final int style;
  final int motif;
  final bool leans;
}

/// Width of [b]'s spine on a shelf [shelf] high.
double spineWidth(Book b, double shelf) => (12 + b.planned * 0.27) * shelf / 104;

Paint _fill(Color c) => Paint()..color = c;

Paint _pen(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round;

/// [text] centred at the origin, on one line no wider than [max].
void _label(Canvas canvas, String text, TextStyle style, double max) {
  final p = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: '…',
  )..layout(maxWidth: max);
  p.paint(canvas, Offset(-p.width / 2, -p.height / 2));
  p.dispose();
}

/// A spine standing on ([x], [y]) on a shelf [shelf] high. [lettered]: with its title.
void paintSpine(Canvas canvas, double x, double y, double shelf, Book b, {bool lettered = false}) {
  final look = BookLook(b.id);
  final w = spineWidth(b, shelf);
  final h = look.height * shelf;
  final t = y - h;
  final box = Rect.fromLTWH(x, t, w, h);
  canvas.save();
  canvas.clipRRect(RRect.fromRectAndRadius(box, Radius.circular(math.min(2.4, w * 0.16))));
  if (b.finished) {
    _binding(canvas, box, look);
    if (lettered && w >= 14) {
      final label = look.style == 4;
      canvas.save();
      canvas.translate(x + w / 2, t + h * (label ? 0.42 : 0.44));
      canvas.rotate(math.pi / 2);
      _label(
        canvas,
        b.name,
        ewText(math.min(10, w * 0.5), 620, width: 82, height: 1, color: label ? const Color(0xFF3A2430) : _lettering),
        h * (label ? 0.44 : 0.52),
      );
      canvas.restore();
    }
  } else {
    // Never bound: folded sheets held by red thread.
    canvas.drawRect(box, _fill(const Color(0xFFD8CDB4)));
    final sheet = _pen(const Color(0xFFA99B7E), 0.6);
    for (var i = 1.5; i < w; i += 2.2) {
      canvas.drawLine(Offset(x + i, t), Offset(x + i, y), sheet);
    }
    for (final f in const [0.18, 0.38, 0.62, 0.82]) {
      canvas.drawLine(Offset(x, t + h * f), Offset(x + w, t + h * f + 1.5), _pen(_thread, 1.3));
    }
  }
  // Round: dark at both edges, light left of the middle.
  canvas.drawRect(
    box,
    Paint()
      ..shader = ui.Gradient.linear(
        box.topLeft,
        box.topRight,
        const [Color(0x6B000000), Color(0x1AFFFFFF), Color(0x33FFFFFF), Color(0x0A000000), Color(0x80000000)],
        const [0, 0.18, 0.35, 0.62, 1],
      ),
  );
  canvas.restore();
}

void _binding(Canvas canvas, Rect r, BookLook look) {
  final w = r.width;
  final h = r.height;
  canvas.drawRect(r, _fill(look.cloth));
  void line(double f, [double size = 1]) =>
      canvas.drawRect(Rect.fromLTWH(r.left, r.top + h * f, w, size), _fill(_gilt));
  switch (look.style) {
    case 0: // double gilt lines
      line(0.07);
      line(0.10);
      line(0.90);
      line(0.93);
    case 1: // coloured bands
      canvas.drawRect(Rect.fromLTWH(r.left, r.top + h * 0.10, w, h * 0.13), _fill(look.band));
      canvas.drawRect(Rect.fromLTWH(r.left, r.top + h * 0.80, w, h * 0.10), _fill(look.band));
      for (final f in const [0.10, 0.23, 0.80, 0.90]) {
        line(f, 0.8);
      }
    case 2: // raised cords
      for (final f in const [0.12, 0.30, 0.70, 0.88]) {
        final y = r.top + h * f;
        canvas.drawRect(
          Rect.fromLTWH(r.left, y - 2.5, w, 5.5),
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(0, y - 2.5),
              Offset(0, y + 3),
              const [Color(0x38FFFFFF), Color(0x59000000)],
            ),
        );
      }
    case 3: // temple-border teeth
      final n = math.max(2, (w / 5).round());
      final s = w / n;
      for (final (y, d) in [(r.top + h * 0.16, -1.0), (r.top + h * 0.86, 1.0)]) {
        final teeth = Path();
        for (var i = 0; i < n; i++) {
          teeth
            ..moveTo(r.left + i * s, y)
            ..lineTo(r.left + i * s + s / 2, y + d * s * 0.9)
            ..lineTo(r.left + i * s + s, y);
        }
        canvas.drawPath(teeth, _fill(_gilt));
        canvas.drawRect(Rect.fromLTWH(r.left, y + (d < 0 ? 1.5 : -2.3), w, 0.8), _fill(_gilt));
      }
    default: // paper label
      final label = Rect.fromLTWH(r.left + w * 0.12, r.top + h * 0.18, w * 0.76, h * 0.48);
      canvas.drawRect(label, _fill(const Color(0xFFEFE6CF)));
      if (w > 9) canvas.drawRect(label.deflate(1.5), _pen(look.band, 0.8));
  }
  if (w > 9 && look.style != 4) {
    paintMotif(canvas, look.motif, Offset(r.left + w / 2, r.top + h * (look.style == 2 ? 0.79 : 0.74)), math.min(3.6, w * 0.2));
  }
}

/// The small gilt stamp of a book: ring, diamond, star or crescent.
void paintMotif(Canvas canvas, int kind, Offset at, double r) {
  final pen = _pen(_gilt, math.max(0.7, r * 0.22));
  switch (kind) {
    case 0:
      canvas.drawCircle(at, r, pen);
      canvas.drawCircle(at, r * 0.4, _fill(_gilt));
    case 1:
      canvas.drawPath(
        Path()
          ..addPolygon([
            at + Offset(0, -r * 1.3),
            at + Offset(r * 0.8, 0),
            at + Offset(0, r * 1.3),
            at + Offset(-r * 0.8, 0),
          ], true),
        pen,
      );
    case 2:
      for (var i = 0; i < 8; i++) {
        final d = Offset.fromDirection(i * math.pi / 4);
        canvas.drawLine(at + d * r * 0.4, at + d * r * 1.1, pen);
      }
    default:
      canvas.drawArc(Rect.fromCircle(center: at - Offset(r * 0.1, 0), radius: r), 0.6, 4.6, false, pen);
      canvas.drawCircle(at + Offset(r * 0.45, 0), r * 0.3, _fill(_gilt));
  }
}

/// One spine as a widget on a shelf.
class SpinePainter extends CustomPainter {
  const SpinePainter(this.book);

  final Book book;

  @override
  void paint(Canvas canvas, Size size) => paintSpine(canvas, 0, size.height, size.height, book, lettered: true);

  @override
  bool shouldRepaint(SpinePainter old) => old.book.id != book.id;
}

/// The front of a closed book, its pages showing on the right.
class CoverPainter extends CustomPainter {
  const CoverPainter(this.book, {this.pageEdge = true});

  final Book book;

  /// Pages seen from the side (off while the cover swings open).
  final bool pageEdge;

  /// Thickness of the pages for a cover [height] high.
  static double edge(Book b, double height) => math.max(5, (12 + b.planned * 0.27) * height / 210);

  @override
  void paint(Canvas canvas, Size size) {
    final look = BookLook(book.id);
    final d = pageEdge ? edge(book, size.height) : 0.0;
    final w = size.width - d;
    final h = size.height;
    if (pageEdge) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(size.width / 2, h + 2), width: size.width * 1.1, height: 9),
        _fill(const Color(0x59000000)),
      );
      canvas.drawPath(
        Path()..addPolygon([Offset(w - 3, 0), Offset(w + d, 5), Offset(w + d, h + 2), Offset(w - 3, h)], true),
        _fill(shade(book.finished ? look.cloth : const Color(0xFFD8CDB4), -0.45)),
      );
      canvas.drawPath(
        Path()..addPolygon([Offset(w - 3, 3), Offset(w + d - 1.5, 7), Offset(w + d - 1.5, h - 1), Offset(w - 3, h - 3)], true),
        _fill(const Color(0xFFEDE1C2)),
      );
      for (var i = 1.5; i < d - 1.5; i += 1.5) {
        canvas.drawLine(Offset(w + i, 3 + i * 0.6), Offset(w + i, h - 3 + i * 0.4), _pen(const Color(0x80785A32), 0.5));
      }
    }
    final front = Rect.fromLTWH(0, 0, w, h);
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(front, const Radius.circular(2.5)));
    if (book.finished) {
      _cloth(canvas, front, look);
    } else {
      canvas.drawRect(front, _fill(const Color(0xFFE2D7BC)));
      for (final f in const [0.18, 0.38, 0.62, 0.82]) {
        canvas.drawLine(Offset(0, h * f), Offset(w * 0.09, h * f + 1), _pen(_thread, 1.8));
      }
      canvas.drawLine(Offset(w * 0.09, h * 0.18), Offset(w * 0.09, h * 0.82), _pen(_thread, 1.4));
    }
    final title = TextPainter(
      text: TextSpan(
        text: book.name,
        style: ewText(h * 0.082, 700, width: 88, height: 1.12, color: book.finished ? _lettering : inkColor),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 4,
      ellipsis: '…',
    )..layout(minWidth: w * 0.68, maxWidth: w * 0.68);
    title.paint(canvas, Offset(w * 0.195, h * 0.13));
    title.dispose();
    // The hinge along the spine.
    canvas.drawRect(
      front,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(w, 0),
          const [
            Color(0x73000000), Color(0x33FFFFFF), Color(0x66000000), Color(0x14FFFFFF), Color(0x12FFFFFF), Color(0x2E000000),
          ],
          const [0, 0.05, 0.085, 0.12, 0.6, 1],
        ),
    );
    canvas.restore();
  }

  void _cloth(Canvas canvas, Rect r, BookLook look) {
    final w = r.width;
    final h = r.height;
    canvas.drawRect(r, _fill(look.cloth));
    final weave = LevelRng(_bookSeed, book.id + 1);
    for (var i = 0; i < 220; i++) {
      canvas.drawRect(
        Rect.fromLTWH(weave.nextDouble() * w, weave.nextDouble() * h, weave.nextDouble() * 9, 0.7),
        _fill(i.isOdd ? const Color(0x0DFFFFFF) : const Color(0x12000000)),
      );
    }
    canvas.drawRect(Rect.fromLTWH(w * 0.13, h * 0.05, w * 0.81, h * 0.9), _pen(_gilt, 1.1));
    canvas.drawRect(Rect.fromLTWH(w * 0.16, h * 0.072, w * 0.75, h * 0.856), _pen(_gilt, 0.6));
    for (final (x, y) in const [(0.21, 0.105), (0.86, 0.105), (0.21, 0.895), (0.86, 0.895)]) {
      paintMotif(canvas, look.motif, Offset(w * x, h * y), w * 0.03);
    }
    final sun = Offset(w * 0.535, h * 0.7);
    final ray = _pen(_gilt, 1);
    for (var i = 0; i < 16; i++) {
      final d = Offset.fromDirection(i * math.pi / 8);
      canvas.drawLine(sun + d * w * 0.12, sun + d * w * (i.isOdd ? 0.17 : 0.21), ray);
    }
    canvas.drawCircle(sun, w * 0.12, ray);
    paintMotif(canvas, look.motif, sun, w * 0.075);
  }

  @override
  bool shouldRepaint(CoverPainter old) => old.book.id != book.id || old.pageEdge != pageEdge;
}

/// Handwriting: [rows] lines, written up to [done] (0 to 1). Returns where the pen is, or null
/// when nothing or everything is written. The words come from [seed].
Offset? paintInk(Canvas canvas, Offset at, double width, int rows, double gap, int seed, double done) {
  final r = LevelRng(_inkSeed, seed);
  final pen = _pen(inkColor, 1.1);
  Offset? nib;
  for (var i = 0; i < rows; i++) {
    final written = (done * rows - i).clamp(0.0, 1.0);
    final full = width * (i == rows - 1 ? 0.55 : 0.93 + r.nextDouble() * 0.07);
    var x = r.nextInt(5) == 0 && i > 0 ? width * 0.08 : 0.0;
    final y = at.dy + i * gap;
    final path = Path();
    while (x < full) {
      final word = 8 + r.nextDouble() * 18;
      final k = r.nextDouble();
      final end = math.min(x + word, full);
      if (written * full > x) {
        path.moveTo(at.dx + x, y);
        for (var q = x; q < math.min(end, written * full); q += 1.6) {
          path.lineTo(at.dx + q, y - 1.4 + math.sin(q * 1.9 + k * 9) * 1.7 * (0.5 + 0.5 * math.sin(q * 0.63 + k * 20)));
        }
      }
      x += word + 4.5;
    }
    if (written > 0) canvas.drawPath(path, pen);
    if (written > 0 && written < 1) nib = Offset(at.dx + written * full, y - 1);
  }
  return nib;
}

/// The outline of one page of an open book, from the fold at x = 0 to [reach] (negative: left page).
Path pageShape(double reach, double h, [double drop = 0]) => Path()
  ..moveTo(0, -h / 2 + 5 + drop)
  ..cubicTo(reach * 0.25, -h / 2 - 5 + drop, reach * 0.7, -h / 2 - 1 + drop, reach, -h / 2 + 3 + drop)
  ..lineTo(reach, h / 2 - 2 + drop)
  ..cubicTo(reach * 0.7, h / 2 - 6 + drop, reach * 0.25, h / 2 - 9 + drop, 0, h / 2 + 1 + drop)
  ..close();

/// The shadow of the fold and the page's outer edge.
Paint pageShadow(double reach) => Paint()
  ..shader = ui.Gradient.linear(
    Offset.zero,
    Offset(reach, 0),
    const [Color(0x803C1E14), Color(0x295A3C1E), Color(0x00FFFFFF), Color(0x295A3C1E)],
    const [0, 0.12, 0.35, 1],
  );
