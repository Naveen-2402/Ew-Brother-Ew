import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../core/logical_day.dart';
import '../../../domain/letters.dart';
import '../../core/theme.dart';
import '../play/game_scene.dart';
import '../today/sky_scene.dart';
import 'letter_art.dart';
import 'sea_scene.dart' show SeaTag, backLabel;

/// Letters in the village post office: a pigeonhole for each of the next twelve months, and what
/// came back on the counter.

/// Height of the counter at the foot of the page.
const _counterTall = 206.0;

/// The letters that come back in each of the twelve months from [today] on. Surprises and later
/// ones have no pigeonhole.
List<List<Letter>> pigeonholes(Iterable<Letter> away, String today) {
  final now = LogicalDay.parse(today);
  final out = List.generate(12, (_) => <Letter>[]);
  for (final l in away) {
    if (l.surprise) continue;
    final d = LogicalDay.parse(l.opens);
    final i = (d.year - now.year) * 12 + d.month - now.month;
    if (i >= 0 && i < 12) out[i].add(l);
  }
  return out;
}

class PostScene extends StatelessWidget {
  const PostScene({
    super.key,
    required this.away,
    required this.back,
    required this.today,
    required this.sent,
    required this.padding,
    required this.onAway,
    required this.onMany,
    required this.onBack,
  });

  /// Letters on their way.
  final List<Letter> away;

  /// Came back, not opened yet.
  final List<Letter> back;
  final String today;

  /// The letter just sealed: it drops into its place.
  final int? sent;
  final EdgeInsets padding;
  final ValueChanged<Letter> onAway;

  /// Several in one pigeonhole.
  final VoidCallback onMany;
  final ValueChanged<Letter> onBack;

  Widget _hole(int i, List<Letter> letters, DateTime month) {
    final first = letters.firstOrNull;
    return Expanded(
      child: Semantics(
        button: first != null,
        child: GestureDetector(
          onTap: first == null ? null : (letters.length > 1 ? onMany : () => onAway(first)),
          child: Container(
            margin: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF1A0E18), Color(0xFF3A2430)],
              ),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0xFF9A6A48), width: 1.6),
            ),
            child: Column(
              children: [
                Expanded(
                  child: first == null
                      ? const SizedBox.expand()
                      : TweenAnimationBuilder<double>(
                          key: ValueKey(letters.length),
                          tween: Tween(begin: letters.any((l) => l.id == sent) ? 0 : 1, end: 1),
                          duration: const Duration(milliseconds: 900),
                          curve: Curves.easeOutBack,
                          builder: (context, t, _) => CustomPaint(
                            size: Size.infinite,
                            painter: _HolePainter(count: letters.length, seed: first.id, fall: t),
                          ),
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    first == null ? monthShort[month.month - 1] : formatShortDate(first.opens),
                    maxLines: 1,
                    style: ewText(12, first == null ? 560 : 640, color: first == null ? const Color(0x73F0D8B0) : EwColors.dark.text),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = LogicalDay.parse(today);
    final months = [for (var i = 0; i < 12; i++) DateTime(now.year, now.month + i)];
    final holes = pigeonholes(away, today);
    final landed = back.firstOrNull;
    final (from, to) = (months.first, months.last);
    return Stack(
      fit: StackFit.expand,
      children: [
        StillPicture(
          painter: PostWallPainter(counter: _counterTall + padding.bottom),
          id: padding.bottom,
          color: const Color(0xFF2A1C2A),
        ),
        Positioned(
          left: 12,
          right: 12,
          top: padding.top + 74,
          bottom: padding.bottom + _counterTall + 16,
          child: Container(
            padding: const EdgeInsets.fromLTRB(7, 8, 7, 7),
            decoration: BoxDecoration(
              color: const Color(0xFF6A4434),
              borderRadius: BorderRadius.circular(8),
              boxShadow: const [BoxShadow(color: Color(0x73000000), blurRadius: 14, offset: Offset(0, 6))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 0, 6, 4),
                  child: Text(
                    '${monthShort[from.month - 1]} ${from.year} to ${monthShort[to.month - 1]} ${to.year}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ewText(13, 680, color: const Color(0xFFF0D8B0)),
                  ),
                ),
                for (var r = 0; r < 4; r++)
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [for (var i = r * 3; i < r * 3 + 3; i++) _hole(i, holes[i], months[i])],
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (landed != null)
          Positioned(
            left: 16,
            right: 16,
            bottom: padding.bottom + 58,
            child: Semantics(
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onBack(landed),
                child: Column(
                  children: [
                    SizedBox(
                      height: 104,
                      width: double.infinity,
                      child: CustomPaint(painter: _CounterPainter(landed.id)),
                    ),
                    SeaTag(text: backLabel(back), news: true),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// One to three envelopes in a pigeonhole. [fall]: 0 above it, 1 lying in it.
class _HolePainter extends CustomPainter {
  const _HolePainter({required this.count, required this.seed, required this.fall});

  final int count;
  final int seed;
  final double fall;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final at = Offset(size.width / 2, size.height * 0.56);
    paintGlow(canvas, at, size.longestSide * 0.6, const Color(0xFFFFB860), 0.25);
    final w = math.min(size.width * 0.64, size.height * 1.15);
    for (var k = math.min(count, 3) - 1; k >= 0; k--) {
      final drop = k == 0 ? (1 - fall) * -size.height : 0.0;
      paintEnvelope(canvas, at + Offset(k * 5.0, drop - k * 6.0), w, k == 0 ? -0.06 : 0.10, seed: seed + k);
    }
  }

  @override
  bool shouldRepaint(_HolePainter old) => old.count != count || old.seed != seed || old.fall != fall;
}

class _CounterPainter extends CustomPainter {
  const _CounterPainter(this.seed);

  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final at = size.center(Offset.zero);
    paintGlow(canvas, at, 130, const Color(0xFFFFD890), 0.4);
    paintEnvelope(canvas, at, 120, -0.05, seed: seed);
  }

  @override
  bool shouldRepaint(_CounterPainter old) => old.seed != seed;
}

/// Boards, lamplight and the counter.
class PostWallPainter extends CustomPainter {
  const PostWallPainter({required this.counter});

  /// Height of the counter.
  final double counter;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final top = h - counter;
    paintWall(canvas, Rect.fromLTRB(0, 0, w, top), const Color(0xFF3E2A3C), 9, 8);
    canvas.drawRect(
      Rect.fromLTRB(0, 0, w, 130),
      Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 130), const [Color(0xCC0E0816), Color(0x000E0816)]),
    );
    paintGlow(canvas, Offset(w / 2, 140), 230, const Color(0xFFFFA850), 0.30);
    paintWall(canvas, Rect.fromLTRB(0, top, w, h), const Color(0xFF5A3830), 4, 2);
    canvas.drawRect(
      Rect.fromLTRB(0, top, w, top + 16),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, top), Offset(0, top + 16), const [Color(0xFFD09A68), Color(0xFF7A4A34)]),
    );
    canvas.drawRect(Rect.fromLTRB(0, top + 16, w, top + 26), Paint()..color = mixColor(const Color(0xFF5A3830), Colors.black, 0.6));
  }

  @override
  bool shouldRepaint(PostWallPainter old) => old.counter != counter;
}
