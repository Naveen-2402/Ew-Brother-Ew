import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/format.dart';
import '../../../../domain/library.dart';
import '../../../core/theme.dart';
import '../focus_scene.dart';
import 'book_art.dart';

/// Takes [book] off the shelf: its cover swings open on what it is about.
Future<void> openBook(BuildContext context, Book book) => showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Put the book back',
      barrierColor: const Color(0xD90D070B),
      transitionDuration: const Duration(milliseconds: 220),
      transitionBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      pageBuilder: (_, _, _) => _BookView(book: book),
    );

class _BookView extends StatefulWidget {
  const _BookView({required this.book});

  final Book book;

  @override
  State<_BookView> createState() => _BookViewState();
}

class _BookViewState extends State<_BookView> with SingleTickerProviderStateMixin {
  late final _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));
  late final _swing = CurvedAnimation(parent: _open, curve: const Interval(0.15, 1, curve: Curves.easeInOutCubic));

  @override
  void initState() {
    super.initState();
    _open.forward();
  }

  @override
  void dispose() {
    _swing.dispose();
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.book;
    final width = math.min(190.0, (MediaQuery.sizeOf(context).width - 36) / 2);
    final height = width * 1.42;
    return Center(
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: width * 2,
              height: height,
              child: AnimatedBuilder(
                animation: _swing,
                builder: (_, _) {
                  final t = _swing.value;
                  return Transform.translate(
                    offset: Offset(-(1 - t) * width / 2, 0), // closed: in the middle
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          left: width,
                          width: width,
                          height: height,
                          child: _Page(cloth: BookLook(b.id).cloth, left: false, child: _About(book: b)),
                        ),
                        Positioned(
                          left: width,
                          width: width,
                          height: height,
                          child: Transform(
                            alignment: Alignment.centerLeft,
                            transform: Matrix4.identity()
                              ..setEntry(3, 2, 0.0011)
                              ..rotateY(math.pi * t),
                            child: t < 0.5
                                ? CustomPaint(painter: CoverPainter(b, pageEdge: false))
                                : Transform.flip(
                                    flipX: true,
                                    child: _Page(cloth: BookLook(b.id).cloth, left: true, child: _Plate(book: b)),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 22),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: EwColors.dark.text),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Put it back'),
            ),
          ],
        ),
      ),
    );
  }
}

/// One page inside its cover.
class _Page extends StatelessWidget {
  const _Page({required this.cloth, required this.left, required this.child});

  final Color cloth;
  final bool left;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _PagePainter(cloth: cloth, left: left),
        child: Padding(
          padding: EdgeInsets.fromLTRB(left ? 16 : 18, 20, left ? 18 : 16, 20),
          child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.15, child: child),
        ),
      );
}

class _PagePainter extends CustomPainter {
  const _PagePainter({required this.cloth, required this.left});

  final Color cloth;
  final bool left;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = cloth);
    final reach = (size.width - 5) * (left ? -1 : 1);
    canvas.translate(left ? size.width : 0, size.height / 2);
    final h = size.height - 12;
    for (final drop in const [3.0, 1.5]) {
      canvas.drawPath(pageShape(reach, h, drop), Paint()..color = const Color(0xFFD9CBA8));
    }
    final page = pageShape(reach, h);
    canvas.drawPath(page, Paint()..color = paperColor);
    canvas.drawPath(page, pageShadow(reach));
  }

  @override
  bool shouldRepaint(_PagePainter old) => false;
}

/// The picture facing the title: the library outside, in the light the session ended in.
class _Plate extends StatelessWidget {
  const _Plate({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    final day = daylight(book.end);
    return Center(
      child: AspectRatio(
        aspectRatio: 0.82,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(border: Border.all(color: inkColor, width: 1.5)),
          child: ClipRect(
            child: LayoutBuilder(
              builder: (_, box) {
                final s = box.biggest;
                final water = s.height * 0.72;
                return CustomPaint(
                  size: s,
                  painter: SkyPainter(
                    body: Offset(s.width * 0.68, s.height * 0.2),
                    moon: s.width * 0.08,
                    horizon: water,
                    day: day,
                  ),
                  foregroundPainter: VillagePainter(
                    origin: Offset(s.width / 2, water),
                    unit: s.width / 190,
                    day: day,
                    lit: day < 0.5 ? 1 : 0,
                    reflect: true,
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _About extends StatelessWidget {
  const _About({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    final b = book;
    final small = ewText(12.5, 480, color: inkColor, height: 1.35);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          child: Text(
            b.name,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: ewText(20, 760, width: 84, color: const Color(0xFF33202E), height: 1.12),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '${weekdayLong[b.start.weekday - 1]} ${b.start.day} ${monthLong[b.start.month - 1]}, '
          '${formatTime(b.start)} to ${formatTime(b.end)}',
          style: small,
        ),
        const SizedBox(height: 10),
        Text(
          b.finished
              ? '${b.pages} pages, ${b.points} ${b.points == 1 ? 'point' : 'points'}'
              : 'Stopped at page ${b.pages} of ${b.planned}. The rest is blank.',
          style: small,
        ),
      ],
    );
  }
}
