import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable, listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../focus/scene_tools.dart';
import '../today/sky_scene.dart';

/// Numbers as mountains by a lake (Stats, Your week): one mountain per day, exactly as high as its
/// number; more than ten stand together as one range. The rock is a shader (shaders/mountain.frag),
/// the outline is drawn here. The lake goes on below as the page.

/// The deep water, which is also the colour of the page below the scene.
Color waterColor(SkyLight l) => l.tint(const Color(0xFF0E1A33), const Color(0xFF241D3E), const Color(0xFF123A57));

/// The colours of the words on the water: always light. Its panels and lines let the water through.
EwColors waterWords(Color water) => EwColors(
      bg: water,
      surface: const Color(0x1FDCE8FF),
      surfaceHigh: const Color(0x3DDCE8FF),
      text: const Color(0xFFF2ECE3),
      muted: const Color(0xFFBAC8DC),
      good: const Color(0xFFA6E38E),
      warn: const Color(0xFFFFB547),
      bad: const Color(0xFFFF8A84),
      insta: const Color(0xFFF58BB0),
      shorts: const Color(0xFF8EC9FF),
      onAccent: const Color(0xFF1C1524),
    );

/// Where the mountains stand, in px.
class RangeLayout {
  RangeLayout({required this.width, required this.count});

  final double width;
  final int count;

  static const _side = 16.0;

  /// The highest mountain.
  static const tallest = 160.0;

  double get slot => (width - 2 * _side) / math.max(1, count);

  /// Each on its own, or one range.
  bool get alone => count <= 10;

  /// Half as wide as the foot: it never reaches the middle of the next one, so no top is hidden.
  double get foot => math.min(slot * 0.95, 92.0);

  double x(int i) => _side + slot * (i + 0.5);

  /// The one under a finger at [dx].
  int at(double dx) => ((dx - _side) / slot).floor().clamp(0, math.max(0, count - 1));

  /// The outline of mountain [i], [high] px, standing on [base].
  Path mountain(int i, double base, double high) {
    final left = <Offset>[];
    final right = <Offset>[];
    // Steeper towards the top, with a few ledges.
    for (var k = 0; k < 7; k++) {
      final t = k / 7;
      final out = foot * math.pow(1 - t, 1.22).toDouble();
      double ledge(int n) => k == 0 ? 0 : (scatter(i * 7 + k, n) - 0.5) * foot * 0.10;
      left.add(Offset(x(i) - out + ledge(41), base - high * t));
      right.add(Offset(x(i) + out + ledge(42), base - high * t));
    }
    return Path()..addPolygon([...left, Offset(x(i), base - high), ...right.reversed], true);
  }

  /// All of them as one range, each point exactly as high as its number ([highs], px). The ground
  /// between two of them stays a little below the straight line, so nothing looks higher than it is.
  Path range(List<double> highs, double base) {
    final points = <Offset>[Offset(0, base), Offset(0, base - highs.first * 0.8)];
    for (var i = 0; i < count; i++) {
      points.add(Offset(x(i), base - highs[i]));
      if (i == count - 1) continue;
      final middle = (highs[i] + highs[i + 1]) / 2;
      points.add(Offset(x(i) + slot * (0.38 + 0.24 * scatter(i, 43)), base - middle * (0.84 + 0.12 * scatter(i, 44))));
    }
    points
      ..add(Offset(width, base - highs.last * 0.8))
      ..add(Offset(width, base));
    return Path()..addPolygon(points, true);
  }
}

/// What the mountains show.
@immutable
class RangeData {
  const RangeData({
    required this.values,
    this.parts,
    required this.tone,
    this.partTone,
    this.average,
    required this.labels,
    required this.titles,
    required this.numbers,
  });

  final List<double> values;

  /// The lower part of each value (Instagram of all reels), in [partTone].
  final List<double>? parts;
  final Color tone;
  final Color? partTone;

  /// A line across, in the unit of [values].
  final double? average;

  /// On the shore; null where there's no room.
  final List<String?> labels;

  /// Day and exact number, for the sign on the chosen mountain.
  final List<String> titles;
  final List<String> numbers;

  int get count => values.length;
}

/// The mountains with their lake. A tap (or a finger moved across) puts a sign with the exact number
/// on a mountain; a tap on the sign calls [onOpen]. Not for screen readers (a [SkyScene] hides what
/// stands in front of it): the words next to it have the numbers, too.
class Mountains extends StatefulWidget {
  const Mountains({super.key, required this.data, required this.light, required this.page, this.drag = true, this.onOpen});

  final RangeData data;
  final ValueListenable<SkyLight> light;

  /// The colour the lake ends in.
  final Color page;

  /// Off where a finger moved across turns the page.
  final bool drag;
  final void Function(int i)? onOpen;

  /// The lake, up to the shore. The horizon of the sky behind it.
  static const lake = 66.0;

  /// The room it needs: the lake, the highest mountain and the sign on it.
  static double heightOf(BuildContext context) =>
      lake + RangeLayout.tallest + 22 + _sign(MediaQuery.textScalerOf(context).scale(100) / 100);

  static double _sign(double text) => 20 + 18 * text;

  @override
  State<Mountains> createState() => _MountainsState();
}

class _MountainsState extends State<Mountains> with SingleTickerProviderStateMixin {
  late final _grow = AnimationController(vsync: this, duration: const Duration(milliseconds: 620));
  late final _eased = CurvedAnimation(parent: _grow, curve: Curves.easeOutCubic);
  List<double> _from = const [];
  List<double> _to = const [];
  List<double> _fromParts = const [];
  List<double> _toParts = const [];
  int _chosen = 0;
  ui.FragmentShader? _rock;

  @override
  void initState() {
    super.initState();
    _chosen = widget.data.count - 1;
    _aim();
    loadShader('shaders/mountain.frag').then((s) {
      if (!mounted) {
        s?.dispose();
        return;
      }
      setState(() => _rock = s);
    });
  }

  @override
  void didUpdateWidget(Mountains old) {
    super.didUpdateWidget(old);
    if (!listEquals(old.data.titles, widget.data.titles)) _chosen = widget.data.count - 1; // other days
    if (!listEquals(old.data.values, widget.data.values) || !listEquals(old.data.parts, widget.data.parts)) _aim();
  }

  static List<double> _between(List<double> a, List<double> b, double t) =>
      [for (var i = 0; i < b.length; i++) a[i] + (b[i] - a[i]) * t];

  /// From where they are now to the new heights (0 to 1 of the highest); other days grow anew.
  void _aim() {
    final d = widget.data;
    final top = d.values.fold<double>(0, math.max);
    List<double> shares(List<double> v) => [for (final x in v) top <= 0 ? 0.0 : x / top];
    final nothing = List<double>.filled(d.count, 0);
    final same = _to.length == d.count;
    _from = same ? _between(_from, _to, _eased.value) : nothing;
    _fromParts = same ? _between(_fromParts, _toParts, _eased.value) : nothing;
    _to = shares(d.values);
    _toParts = d.parts == null ? nothing : shares(d.parts!);
    _grow.forward(from: 0); // jumps to the end when the phone has animations off
  }

  @override
  void dispose() {
    _eased.dispose();
    _grow.dispose();
    _rock?.dispose();
    super.dispose();
  }

  void _choose(int i) {
    if (i == _chosen) return;
    HapticFeedback.selectionClick();
    setState(() => _chosen = i);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    if (d.count == 0) return const SizedBox.shrink();
    final text = MediaQuery.textScalerOf(context).scale(100) / 100;
    final open = widget.onOpen;
    return LayoutBuilder(
      builder: (context, box) {
        final l = RangeLayout(width: box.maxWidth, count: d.count);
        final base = box.maxHeight - Mountains.lake;
        final i = math.min(_chosen, d.count - 1);
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (e) => _choose(l.at(e.localPosition.dx)),
                onHorizontalDragUpdate: widget.drag ? (e) => _choose(l.at(e.localPosition.dx)) : null,
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: RangePainter(
                      layout: l,
                      heights: () => _between(_from, _to, _eased.value),
                      parts: d.parts == null ? null : () => _between(_fromParts, _toParts, _eased.value),
                      data: d,
                      chosen: i,
                      light: widget.light,
                      page: widget.page,
                      shader: _rock,
                      text: text,
                      repaint: Listenable.merge([_eased, widget.light]),
                    ),
                  ),
                ),
              ),
            ),
            AnimatedBuilder(
              animation: _eased,
              builder: (context, child) {
                final top = base - RangeLayout.tallest * (_from[i] + (_to[i] - _from[i]) * _eased.value);
                return Positioned(
                  left: 4,
                  right: 4,
                  top: math.max(0.0, top - 14 - Mountains._sign(text)),
                  height: Mountains._sign(text),
                  // Slides with the mountain and never leaves the screen.
                  child: Align(alignment: Alignment((l.x(i) - 4) / (l.width - 8) * 2 - 1, 0), child: child),
                );
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: open == null ? null : () => open(i),
                child: Container(
                  padding: EdgeInsets.fromLTRB(12, 0, open == null ? 12 : 6, 0),
                  decoration: BoxDecoration(
                    color: const Color(0xE6131A30),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0x66F2ECE3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          d.titles[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ewText(12.5, 520, color: const Color(0xFFBAC8DC)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(d.numbers[i], style: ewText(16, 760, width: 88, color: EwColors.dark.text)),
                      if (open != null) const Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFFBAC8DC)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class RangePainter extends CustomPainter {
  RangePainter({
    required this.layout,
    required this.heights,
    required this.parts,
    required this.data,
    required this.chosen,
    required this.light,
    required this.page,
    required this.shader,
    required this.text,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final RangeLayout layout;

  /// 0 to 1 of the highest.
  final List<double> Function() heights;
  final List<double> Function()? parts;
  final RangeData data;
  final int chosen;
  final ValueListenable<SkyLight> light;
  final Color page;
  final ui.FragmentShader? shader;

  /// Text scale of the phone.
  final double text;

  @override
  void paint(Canvas canvas, Size size) {
    final l = light.value;
    final w = size.width;
    final base = size.height - Mountains.lake;
    final highs = [for (final h in heights()) h * RangeLayout.tallest];
    final low = parts == null ? null : [for (final h in parts!()) h * RangeLayout.tallest];

    // The lake: the sky's colour at the shore, the page's at the end, the mountains upside down in it.
    final lake = Rect.fromLTRB(0, base, w, size.height);
    final shore = l.tint(const Color(0xFF39407A), const Color(0xFFB0607A), const Color(0xFF6FA6C4));
    canvas.drawRect(lake, Paint()..shader = ui.Gradient.linear(lake.topLeft, lake.bottomLeft, [mixColor(shore, page, 0.35), page]));
    canvas.save();
    canvas.clipRect(lake);
    canvas.translate(0, base * 1.42);
    canvas.scale(1, -0.42);
    _mountains(canvas, l, base, highs, low);
    canvas.restore();
    canvas.drawRect(
      lake,
      Paint()
        ..shader = ui.Gradient.linear(lake.topLeft, lake.bottomLeft, [
          page.withValues(alpha: 0.42),
          page.withValues(alpha: 0.78),
          page,
        ], const [0, 0.5, 1]),
    );
    final ripple = Paint();
    for (var i = 0; i < w / 9; i++) {
      final t = scatter(i, 51);
      final long = (10 + 40 * scatter(i, 52)) * (0.4 + t);
      ripple.color = const Color(0xFFD4E4FF).withValues(alpha: 0.13 * (1 - t));
      canvas.drawRect(Rect.fromLTWH(scatter(i, 53) * w - long / 2, base + 3 + t * 48, long, 1), ripple);
    }

    _mountains(canvas, l, base, highs, low);
    canvas.drawRect(Rect.fromLTWH(0, base - 0.5, w, 1.5), Paint()..color = const Color(0x4DE6F0FF));

    _averageLine(canvas, base, w);
    // A pole for the sign.
    final at = Offset(layout.x(chosen), base - highs[chosen]);
    canvas.drawLine(
      at,
      at - const Offset(0, 16),
      Paint()
        ..color = const Color(0xFFF2ECE3)
        ..strokeWidth = 1.5,
    );
    canvas.drawCircle(at, 3.2, Paint()..color = const Color(0xFFF2ECE3));

    for (final (i, label) in data.labels.indexed) {
      if (label == null) continue;
      final p = _words(label, i == chosen ? 720 : 560, i == chosen ? const Color(0xFFF2ECE3) : const Color(0xFFBAC8DC));
      final x = (layout.x(i) - p.width / 2).clamp(4.0, math.max<double>(4.0, w - p.width - 4));
      p
        ..paint(canvas, Offset(x, base + 12))
        ..dispose();
    }
  }

  TextPainter _words(String words, double weight, Color color) => TextPainter(
        text: TextSpan(
          text: words,
          style: ewText(11.5, weight, color: color).copyWith(shadows: const [Shadow(color: Color(0xB30A1024), blurRadius: 5)]),
        ),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.linear(math.min(text, 1.4)),
        maxLines: 1,
      )..layout();

  void _averageLine(Canvas canvas, double base, double w) {
    final top = data.values.fold<double>(0, math.max);
    final average = data.average;
    if (average == null || average <= 0 || top <= 0 || data.count < 2) return;
    final y = base - RangeLayout.tallest * math.min(1.0, average / top);
    final dash = Paint()
      ..color = const Color(0x99F2ECE3)
      ..strokeWidth = 1;
    for (var x = 4.0; x < w - 4; x += 9) {
      canvas.drawLine(Offset(x, y), Offset(x + 4, y), dash);
    }
    final p = _words('average', 600, const Color(0xE6F2ECE3));
    p
      ..paint(canvas, Offset(6, y - p.height - 1))
      ..dispose();
  }

  void _mountains(Canvas canvas, SkyLight l, double base, List<double> highs, List<double>? low) {
    if (layout.alone) {
      // The high ones behind. A day with nothing is a flat stone.
      final order = [for (var i = 0; i < highs.length; i++) i]..sort((a, b) => highs[b].compareTo(highs[a]));
      for (final i in order) {
        final x = layout.x(i);
        if (highs[i] < 2) {
          canvas.drawOval(
            Rect.fromCenter(center: Offset(x, base), width: math.min(26.0, layout.slot * 0.5), height: 5),
            Paint()..color = l.tint(const Color(0xFF3A4468), const Color(0xFF6A4A64), const Color(0xFF7C92A6)),
          );
          continue;
        }
        final shape = layout.mountain(i, base, highs[i]);
        _rock(canvas, l, shape, Offset(x, base - highs[i]), base, data.tone, i);
        if (low != null && low[i] > 0.5) {
          canvas.save();
          canvas.clipRect(Rect.fromLTRB(0, base - low[i], layout.width, base + 1));
          _rock(canvas, l, shape, Offset(x, base - highs[i]), base, data.partTone ?? data.tone, i);
          canvas.restore();
        }
      }
      return;
    }
    if (highs.every((h) => h < 1)) return;
    final top = Offset(layout.width / 2, base - RangeLayout.tallest);
    _rock(canvas, l, layout.range(highs, base), top, base, data.tone, 3);
    if (low != null && low.any((h) => h > 0.5)) {
      _rock(canvas, l, layout.range(low, base), top, base, data.partTone ?? data.tone, 3);
    }
  }

  /// Fills [shape] with rock in [tone], lit by the sun or the moon.
  void _rock(Canvas canvas, SkyLight l, Path shape, Offset peak, double base, Color tone, int seed) {
    final rock = l.tint(
      mixColor(const Color(0xFF7C88B0), tone, 0.55),
      mixColor(const Color(0xFF7E6480), tone, 0.50),
      mixColor(const Color(0xFF5E6C7A), tone, 0.46),
    );
    final air = l.tint(const Color(0xFF39407A), const Color(0xFFC07884), const Color(0xFFA6CCDA));
    final sun = l.tint(const Color(0xFF98A4D2), const Color(0xFFFFC8A8), const Color(0xFFFFFFFA));
    final snow = base - RangeLayout.tallest * 0.72;
    final s = shader;
    if (s == null) {
      Color lit(double t) => Color.fromARGB(255, (rock.r * sun.r * t * 255).round(), (rock.g * sun.g * t * 255).round(), (rock.b * sun.b * t * 255).round());
      canvas.drawPath(
        shape,
        Paint()..shader = ui.Gradient.linear(Offset(0, peak.dy), Offset(0, base), [lit(1), mixColor(lit(0.62), air, 0.35)]),
      );
      if (!layout.alone) return;
      canvas.save();
      canvas.clipPath(shape);
      canvas.drawPath(
        Path()..addPolygon([peak, Offset(peak.dx + layout.foot, base), Offset(peak.dx - layout.foot * 0.15, base)], true),
        Paint()..color = const Color(0x4D0A1024),
      );
      canvas.restore();
      return;
    }
    // The light comes from where the sun or the moon stands.
    final path = l.day > 0.5 ? l.sun(1, 1).dx : l.moon(1, 1).dx;
    // The order of the uniforms in the shader file.
    s
      ..setFloat(0, peak.dx)
      ..setFloat(1, peak.dy)
      ..setFloat(2, base)
      ..setFloat(3, layout.alone ? 1 : 0)
      ..setFloat(4, snow)
      ..setFloat(5, rock.r)
      ..setFloat(6, rock.g)
      ..setFloat(7, rock.b)
      ..setFloat(8, air.r)
      ..setFloat(9, air.g)
      ..setFloat(10, air.b)
      ..setFloat(11, sun.r)
      ..setFloat(12, sun.g)
      ..setFloat(13, sun.b)
      ..setFloat(14, ((path - 0.55) / 0.19 - 1).clamp(-1.0, 1.0))
      ..setFloat(15, seed * 3.7);
    canvas.drawPath(shape, Paint()..shader = s);
  }

  @override
  bool shouldRepaint(RangePainter old) => true; // only built again when something changed
}
