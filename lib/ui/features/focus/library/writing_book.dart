import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../domain/library.dart';
import '../../../core/theme.dart';
import '../scene_tools.dart';
import 'book_art.dart';

/// The book a running session writes: a page a minute, line by line, a page turned every second one.
class WritingBook extends StatefulWidget {
  const WritingBook({super.key, required this.book, this.width = 236});

  final Book book;
  final double width;

  @override
  State<WritingBook> createState() => _WritingBookState();
}

class _WritingBookState extends State<WritingBook>
    with SingleTickerProviderStateMixin<WritingBook>, SceneClock<WritingBook> {
  late final _turn = AnimationController(vsync: this, duration: const Duration(milliseconds: 900), value: 1);
  int? _spread;

  /// Minutes written, with the part of the current one.
  double get _written {
    final m = DateTime.now().difference(widget.book.start).inMilliseconds / Duration.millisecondsPerMinute;
    return m.clamp(0.0, widget.book.planned.toDouble());
  }

  @override
  void initState() {
    super.initState();
    clock.addListener(_check);
  }

  void _check() {
    final s = _written ~/ 2;
    if (_spread != null && s > _spread!) _turn.forward(from: 0);
    _spread = s;
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = math.min(_written.floor() + 1, widget.book.planned);
    return Semantics(
      label: 'Writing page $page of ${widget.book.planned}',
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(widget.width, widget.width * 0.68),
          painter: _WritingPainter(
            book: widget.book,
            written: () => _written,
            turn: _turn,
            // Repainted by the clock; with animations off, by the screen's own second tick.
            repaint: Listenable.merge([clock, _turn]),
          ),
        ),
      ),
    );
  }
}

class _WritingPainter extends CustomPainter {
  _WritingPainter({required this.book, required this.written, required this.turn, required Listenable repaint})
      : super(repaint: repaint);

  final Book book;
  final double Function() written;
  final Animation<double> turn;

  static const _rows = 8;

  @override
  void paint(Canvas canvas, Size size) {
    final m = written();
    final w = size.width - 10;
    final h = w * 0.62;
    final half = w / 2 - 2;
    final left = (m ~/ 2) * 2; // finished pages before this spread
    final gap = (h - 34) / _rows;
    final ink = half - 24;
    canvas.translate(size.width / 2, size.height / 2);

    // Lamplight around it.
    canvas.drawCircle(
      Offset.zero,
      w * 0.8,
      Paint()..shader = ui.Gradient.radial(Offset.zero, w * 0.8, const [Color(0x40FFC46E), Color(0x00FFB45A)]),
    );
    // The cover's edge, then the block of pages: written ones pile up on the left.
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(-w / 2 - 5, -h / 2 - 3, w + 10, h + 9), const Radius.circular(5)),
      Paint()..color = BookLook(book.id).cloth,
    );
    canvas.drawRect(Rect.fromLTWH(-4, -h / 2 - 3, 8, h + 9), Paint()..color = const Color(0x59000000));
    for (final side in const [-1.0, 1.0]) {
      final sheets = math.min(5, 1 + (side < 0 ? left : book.planned - left) ~/ 8);
      for (var i = sheets; i >= 1; i--) {
        canvas.drawPath(
          pageShape(side * (half + i * 0.7), h, i.toDouble()),
          Paint()..color = i.isOdd ? const Color(0xFFD9CBA8) : const Color(0xFFEDE1C2),
        );
      }
      _blank(canvas, side * half, h);
    }

    Offset at(double x) => Offset(x, -h / 2 + 18);
    final t = turn.value;
    final now = m - left; // 0..2 within this spread
    Offset? nib;
    if (t < 1 && left >= 2) {
      // The old left page stays until the turning one covers it.
      paintInk(canvas, at(-half + 11), ink, _rows, gap, book.id * 200 + left - 2, 1);
      _number(canvas, -half / 2, h, left - 1);
      final reach = half * math.cos(math.pi * t);
      if (t < 0.5) {
        _blank(canvas, reach, h);
        canvas.save();
        canvas.scale(reach / half, 1);
        paintInk(canvas, at(13), ink, _rows, gap, book.id * 200 + left - 1, 1);
        canvas.restore();
      } else {
        _blank(canvas, reach, h);
      }
    } else {
      nib = paintInk(canvas, at(-half + 11), ink, _rows, gap, book.id * 200 + left, now.clamp(0.0, 1.0));
      _number(canvas, -half / 2, h, left + 1);
      if (left + 2 <= book.planned) {
        nib = paintInk(canvas, at(13), ink, _rows, gap, book.id * 200 + left + 1, (now - 1).clamp(0.0, 1.0)) ?? nib;
        _number(canvas, half / 2, h, left + 2);
      }
    }
    if (nib != null) _pencil(canvas, nib);
  }

  static void _blank(Canvas canvas, double reach, double h) {
    final page = pageShape(reach, h);
    canvas.drawPath(page, Paint()..color = paperColor);
    canvas.drawPath(page, pageShadow(reach));
  }

  static void _number(Canvas canvas, double x, double h, int n) {
    final p = TextPainter(
      text: TextSpan(text: '$n', style: ewText(9, 500, color: const Color(0xFF8A7460))),
      textDirection: TextDirection.ltr,
    )..layout();
    p.paint(canvas, Offset(x - p.width / 2, h / 2 - 19));
    p.dispose();
  }

  static void _pencil(Canvas canvas, Offset tip) {
    canvas.save();
    canvas.translate(tip.dx, tip.dy);
    canvas.rotate(0.5);
    canvas.drawPath(
      Path()..addPolygon(const [Offset.zero, Offset(-2.4, -9), Offset(2.4, -9)], true),
      Paint()..color = const Color(0xFF2A1A24),
    );
    canvas.drawPath(
      Path()
        ..addPolygon(const [
          Offset(-2.4, -9), Offset(-3.8, -14), Offset(-2.6, -58), Offset(2.6, -58), Offset(3.8, -14), Offset(2.4, -9),
        ], true),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-4, 0),
          const Offset(4, 0),
          const [Color(0xFF7A2E1A), Color(0xFFE08A4A), Color(0xFF6A2414)],
          const [0, 0.4, 1],
        ),
    );
    canvas.drawRect(const Rect.fromLTWH(-3.8, -15, 7.6, 2), Paint()..color = const Color(0xFFE9C46A));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WritingPainter old) => true; // rebuilt once a second
}
