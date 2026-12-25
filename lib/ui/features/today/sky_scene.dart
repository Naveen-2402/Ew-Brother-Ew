import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../focus/scene_tools.dart';
import '../play/game_scene.dart';

/// The sky over Today and over the habit garden. It follows the phone's clock (stars and a moon,
/// dawn, day, dusk) unless Settings keep it at day or night; on Today a storm gathers as the reels near the limit. The sky is a shader
/// (shaders/today_sky.frag), what stands in front of it is drawn on top.

Color mixColor(Color a, Color b, double t) => Color.lerp(a, b, t)!;

double _smooth(double from, double to, double x) {
  final t = ((x - from) / (to - from)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// How stormy the sky is (0 to 1) with [reels] watched: clear up to half the limit, a full storm at it.
double stormFor(int reels, int limit) => _smooth(0.5, 1, reels / math.max(1, limit));

/// Where the sun and the moon may go: they rise at [from] (share of the width), cross [span] of it
/// and stay below [top] px. Kept to the right at first, clear of Today's big number.
@immutable
class SkyPath {
  const SkyPath({this.from = 0.55, this.span = 0.38, this.top = 0});

  final double from;
  final double span;
  final double top;

  @override
  bool operator ==(Object other) => other is SkyPath && other.from == from && other.span == span && other.top == top;

  @override
  int get hashCode => Object.hash(from, span, top);
}

/// The light of one moment.
@immutable
class SkyLight {
  /// [hour]: 0 to 24, with minutes as the fraction.
  SkyLight(this.hour, {this.storm = 0})
      : day = _smooth(5.6, 7.4, hour) * (1 - _smooth(17.2, 19, hour)),
        glow = math.max(_bump(hour, 6.3, 0.75), _bump(hour, 18.2, 0.8));

  /// Settings > Appearance: the hour every sky that follows the clock stays at, or null. Set by EwApp.
  static double? held;

  /// The light now. It changes once a minute, or never while it is [held].
  factory SkyLight.now({double storm = 0}) {
    final at = held;
    if (at != null) return SkyLight(at, storm: storm);
    final t = DateTime.now();
    return SkyLight(t.hour + t.minute / 60, storm: storm);
  }

  static double _bump(double hour, double at, double wide) => math.exp(-math.pow((hour - at) / wide, 2).toDouble());

  final double hour;

  /// 0 clear to 1 storm.
  final double storm;

  /// 0 night to 1 day.
  final double day;

  /// 0 to 1: dawn or dusk.
  final double glow;

  /// How many of the windows are lit (0 to 1).
  double get lamps => math.max(1 - day * 1.3, storm * 0.9);

  /// Below [land] (y of the horizon) when it isn't up.
  Offset sun(double width, double land, [SkyPath path = const SkyPath()]) => _arc((hour - 5.9) / 12.6, width, land, path);
  Offset moon(double width, double land, [SkyPath path = const SkyPath()]) =>
      _arc(((hour + 24 - 18.6) % 24) / 11.6, width, land, path);

  static Offset _arc(double t, double width, double land, SkyPath path) {
    final high = math.min(land * 0.70, land - path.top - 16);
    return Offset(width * (path.from + path.span * t), land - math.sin(math.pi * t.clamp(-0.4, 1.4)) * high + 6);
  }

  /// A colour of the land: at night, at dusk and by day, greyer in a storm.
  Color tint(Color night, Color dusk, Color noon) {
    final c = mixColor(mixColor(night, noon, day), dusk, glow * 0.8);
    return mixColor(c, mixColor(const Color(0xFF10131C), const Color(0xFF3A4250), day), storm * 0.62);
  }

  @override
  bool operator ==(Object other) => other is SkyLight && other.hour == hour && other.storm == storm;

  @override
  int get hashCode => Object.hash(hour, storm);
}

/// The sky with something in front of it. Moves for a while after every [wake] and rests then.
class SkyScene extends StatefulWidget {
  const SkyScene({super.key, this.hour, this.storm = 0, required this.land, this.path = const SkyPath(), required this.front});

  /// Always this hour (0 to 24) instead of the clock's.
  final double? hour;

  final double storm;

  /// Height of the land below the horizon, px.
  final double land;

  final SkyPath path;

  /// The pictures in front: [light] changes when they need other colours, [frame] when they
  /// should move, [time] is the seconds so far.
  final Widget Function(ValueListenable<SkyLight> light, Listenable frame, double Function() time) front;

  @override
  State<SkyScene> createState() => _SkySceneState();
}

class _SkySceneState extends State<SkyScene> with GameLoop<SkyScene>, AutomaticKeepAliveClientMixin<SkyScene> {
  late final _light = ValueNotifier<SkyLight>(_now());
  double _storm = 0;
  bool _asked = false;
  ui.FragmentShader? _sky;

  SkyLight _now() {
    final hour = widget.hour;
    return hour == null ? SkyLight.now(storm: _storm) : SkyLight(hour, storm: _storm);
  }

  /// Scrolled away and back it goes on where it was.
  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Off while another tab or page is open.
    if (!TickerMode.valuesOf(context).enabled) {
      rest();
      return;
    }
    if (!_asked) {
      _asked = true;
      loadShader('shaders/today_sky.frag').then((s) {
        if (!mounted) {
          s?.dispose();
          return;
        }
        setState(() => _sky = s);
      });
    }
    wake();
  }

  @override
  void didUpdateWidget(SkyScene old) {
    super.didUpdateWidget(old);
    if (TickerMode.valuesOf(context).enabled) wake(); // new numbers
  }

  @override
  bool step(double dt) {
    final away = widget.storm - _storm;
    final gathering = away.abs() > 0.002;
    _storm = gathering ? _storm + away * math.min(1.0, dt * 1.6) : widget.storm;
    _light.value = _now();
    return gathering;
  }

  @override
  void dispose() {
    _light.dispose();
    _sky?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ExcludeSemantics(
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              painter: SkyPainter(
                light: _light,
                land: widget.land,
                path: widget.path,
                shader: _sky,
                time: () => time,
                repaint: Listenable.merge([frame, _light]),
              ),
            ),
          ),
          widget.front(_light, frame, () => time),
        ],
      ),
    );
  }
}

class SkyPainter extends CustomPainter {
  SkyPainter({
    required this.light,
    required this.land,
    required this.path,
    required this.shader,
    required this.time,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final ValueListenable<SkyLight> light;
  final double land;

  final SkyPath path;
  final ui.FragmentShader? shader;
  final double Function() time;

  /// Seconds between two flashes of lightning.
  static const _wait = 7.3;

  @override
  void paint(Canvas canvas, Size size) {
    final l = light.value;
    final hz = size.height - land;
    final sun = l.sun(size.width, hz, path);
    final moon = l.moon(size.width, hz, path);
    final s = shader;
    if (s == null) {
      final top = l.tint(const Color(0xFF080A1C), const Color(0xFF2C2158), const Color(0xFF0E3773));
      final low = l.tint(const Color(0xFF38366C), const Color(0xFFE88850), const Color(0xFF8EC0D4));
      canvas.drawRect(Offset.zero & size, Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, hz), [top, low]));
      if (l.storm < 0.7) {
        canvas.drawCircle(moon, 16, Paint()..color = const Color(0xFFF2EEDC).withValues(alpha: 1 - l.day));
        canvas.drawCircle(sun, 16, Paint()..color = const Color(0xFFFFE9B0).withValues(alpha: math.max(l.day, l.glow)));
      }
      return;
    }
    final now = time() % 1000 + 20;
    final n = (now / _wait).floor();
    final since = now - n * _wait;
    // Two quick beats, then dark again.
    final flash = l.storm < 0.86 ? 0.0 : math.exp(-since * 9) * 0.8 + (since < 0.16 ? 0.0 : math.exp(-(since - 0.16) * 7) * 0.55);
    // The order of the uniforms in the shader file.
    s
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, now)
      ..setFloat(3, sun.dx)
      ..setFloat(4, sun.dy)
      ..setFloat(5, moon.dx)
      ..setFloat(6, moon.dy)
      ..setFloat(7, l.day)
      ..setFloat(8, l.glow)
      ..setFloat(9, l.storm)
      ..setFloat(10, flash)
      ..setFloat(11, pick(n, 3))
      ..setFloat(12, hz);
    canvas.drawRect(Offset.zero & size, Paint()..shader = s);
  }

  @override
  bool shouldRepaint(SkyPainter old) => old.shader != shader || old.land != land || old.path != path;
}

/// A range of hills from edge to edge, [tall] px high, standing on [y].
Path hills(Size size, double y, double tall, double wide, double seed) {
  final p = Path()..moveTo(0, size.height);
  for (var i = 0; i <= 40; i++) {
    final x = size.width * i / 40;
    p.lineTo(x, y - tall * hillShape(x / wide, seed));
  }
  return p
    ..lineTo(size.width, size.height)
    ..close();
}

double hillShape(double t, double seed) => 0.5 + 0.32 * math.sin(t + seed) + 0.18 * math.sin(t * 2.7 + seed * 2.1);

/// Blades of grass from [top] down to [bottom], paler towards the end. [even]: the same all over,
/// for pieces of lawn that follow each other ([seed] keeps them from looking alike).
void paintGrass(Canvas canvas, SkyLight l, double width, double top, double bottom, int count, {int seed = 0, bool even = false}) {
  final light = l.tint(const Color(0xFF3A6272), const Color(0xFF9A9A62), const Color(0xFF8FCB70));
  final dark = l.tint(const Color(0xFF2A4C58), const Color(0xFF5E6E44), const Color(0xFF3E7C3C));
  final blade = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;
  for (var i = 0; i < count; i++) {
    final t = scatter(i, 1 + seed);
    final x = scatter(i, 2 + seed) * width;
    final y = top + t * (bottom - top);
    final h = 5 + 6 * (even ? scatter(i, 7 + seed) : t);
    blade.color = (i % 3 == 0 ? dark : light).withValues(alpha: 0.5 * (1 - (even ? 0.3 : t * 0.6)));
    canvas.drawPath(
      Path()
        ..moveTo(x, y)
        ..quadraticBezierTo(x + 1, y - h * 0.6, x + 4 - 8 * scatter(i, 3 + seed), y - h),
      blade,
    );
  }
}

/// Like [pick] but without repeating over hundreds of blades, and never in lines.
double scatter(int k, int n) {
  final v = math.sin(k * 12.9898 + n * 78.233) * 43758.5453;
  return v - v.floorToDouble();
}

const _walls = [Color(0xFF9A86A0), Color(0xFFB08E88), Color(0xFF8890B8), Color(0xFFB4A084)];
const _roofs = [Color(0xFF6A4A80), Color(0xFF8A4A50), Color(0xFF4A5C98), Color(0xFF5A5688)];

/// Two ranges of hills far behind the horizon [hz].
void paintFarHills(Canvas canvas, SkyLight l, Size size, double hz) {
  Paint down(double from, double to, Color a, Color b) =>
      Paint()..shader = ui.Gradient.linear(Offset(0, from), Offset(0, to), [a, b]);

  canvas.drawPath(
    hills(size, hz + 4, 46, 88, 1.2),
    down(
      hz - 46,
      hz,
      l.tint(const Color(0xFF2C3260), const Color(0xFF8A4E6E), const Color(0xFF6FA3B4)),
      l.tint(const Color(0xFF3A3C6A), const Color(0xFFC47868), const Color(0xFF9CC4C4)),
    ),
  );
  canvas.drawPath(
    hills(size, hz + 8, 26, 60, 3.4),
    down(
      hz - 26,
      hz + 10,
      l.tint(const Color(0xFF1C2648), const Color(0xFF5C3A5A), const Color(0xFF4E8478)),
      l.tint(const Color(0xFF202A4C), const Color(0xFF6A4258), const Color(0xFF5E9480)),
    ),
  );
}

/// The firs on the nearer hills of [paintFarHills].
void paintFirs(Canvas canvas, SkyLight l, double w, double hz) {
  final fir = Paint()..color = l.tint(const Color(0xFF101936), const Color(0xFF3A2646), const Color(0xFF2F5F56));
  for (var i = 0; i < w / 11.5; i++) {
    if (scatter(i, 4) < 0.35) continue;
    final x = (i + scatter(i, 5)) * 11.5;
    final base = hz + 11 - 26 * hillShape(x / 60, 3.4);
    final h = 9 + 10 * scatter(i, 6);
    for (var k = 0; k < 3; k++) {
      final y = base - h * k * 0.27;
      final half = h * (0.34 - 0.08 * k);
      canvas.drawPath(Path()..addPolygon([Offset(x - half, y), Offset(x, y - h * 0.52), Offset(x + half, y)], true), fir);
    }
  }
}

/// Houses side by side [from] to [to], standing on [ground] (y at x). Returns the windows with light.
List<Offset> paintVillage(
  Canvas canvas,
  SkyLight l, {
  required double from,
  required double to,
  required double Function(double x) ground,
  double scale = 1,
  int seed = 0,
}) {
  // Their colours at night, at dusk and by day.
  Color paint(Color c) => l.tint(
        mixColor(c, const Color(0xFF0A0C1C), 0.45),
        mixColor(c, const Color(0xFF40203A), 0.35),
        mixColor(c, const Color(0xFFFFFFFF), 0.12),
      );
  final windows = <Offset>[];
  var x = from;
  for (var i = 0; x < to - 24 * scale; i++) {
    final kind = (scatter(i, 10 + seed) * 4).floor(); // 1 tower, 2 flat top, 3 round roof
    final wide = (17 + 11 * scatter(i, 11 + seed)) * (kind == 1 ? 0.62 : 1.0) * scale;
    final tall = (15 + 12 * scatter(i, 12 + seed)) * (kind == 1 ? 1.5 : 1.0) * scale;
    final wall = paint(_walls[(scatter(i, 13 + seed) * 4).floor()]);
    final roof = paint(_roofs[(scatter(i, 14 + seed) * 4).floor()]);
    final y = ground(x);
    final top = y - tall;
    canvas.drawRect(
      Rect.fromLTRB(x, top, x + wide, y + 4),
      Paint()
        ..shader = ui.Gradient.linear(Offset(x, 0), Offset(x + wide, 0), [wall, mixColor(wall, const Color(0xFF0A0C1C), 0.35)]),
    );
    final h = scale * switch (kind) { 1 => 14.0, 2 => 6.0, _ => 10.0 };
    final shape = Path()..moveTo(x - 2, top);
    if (kind == 3) {
      shape
        ..quadraticBezierTo(x, top - h * 1.7, x + wide / 2, top - h * 1.15)
        ..quadraticBezierTo(x + wide, top - h * 1.7, x + wide + 2, top);
    } else {
      shape.lineTo(x + wide * (kind == 2 ? 0.2 : 0.5), top - h);
      if (kind == 2) shape.lineTo(x + wide * 0.8, top - h);
      shape.lineTo(x + wide + 2, top);
    }
    canvas.drawPath(
      shape..close(),
      Paint()
        ..shader = ui.Gradient.linear(Offset(x, top - h), Offset(x + wide, top), [
          mixColor(roof, const Color(0xFFC8D4FF), 0.22),
          mixColor(roof, const Color(0xFF000000), 0.25),
        ]),
    );
    final across = math.max(1, (wide / (8 * scale)).floor());
    final rows = math.max(1, ((tall - 4 * scale) / (8 * scale)).floor());
    for (var r = 0; r < rows; r++) {
      for (var k = 0; k < across; k++) {
        windows.add(Offset(x + wide * (k + 0.5) / across, top + (6 + 8.0 * r) * scale));
      }
    }
    x += wide + (kind == 1 ? 4.0 : 2.5 + 5 * scatter(i, 15 + seed)) * scale;
  }
  final dark = Paint()..color = l.tint(const Color(0xFF141A30), const Color(0xFF3A2A4A), const Color(0xFF3E5A78));
  final warm = Paint()..color = const Color(0xFFFFD680);
  final frame = Paint()..color = const Color(0xB31E1628);
  final lit = <Offset>[];
  for (final (i, at) in windows.indexed) {
    final on = l.lamps > 0.05 + scatter(i, 16) * 0.75;
    if (on) {
      lit.add(at);
      paintGlow(canvas, at, 8.5 * scale, const Color(0xFFFFA040), 0.4);
    }
    canvas.drawRect(Rect.fromCenter(center: at, width: 3.6 * scale, height: 4.4 * scale), on ? warm : dark);
    canvas.drawRect(Rect.fromCenter(center: at, width: 0.6 * scale, height: 4.4 * scale), frame);
  }
  return lit;
}

/// The village on its hill under Today's sky; the meadow in front runs out into the page.
class VillageHillPainter extends CustomPainter {
  VillageHillPainter({required this.light, required this.land, required this.page}) : super(repaint: light);

  final ValueListenable<SkyLight> light;
  final double land;

  /// The page's own colour.
  final Color page;

  @override
  void paint(Canvas canvas, Size size) {
    final l = light.value;
    final w = size.width;
    final hz = size.height - land;
    paintFarHills(canvas, l, size, hz);
    paintFirs(canvas, l, w, hz);
    paintVillage(canvas, l, from: w * 0.40, to: w, ground: (x) => hz + 9 - 3 * math.sin(x / 40));

    final meadow = Path()..moveTo(0, size.height);
    for (var i = 0; i <= 40; i++) {
      final x = w * i / 40;
      meadow.lineTo(x, hz + 10 - 5 * math.sin(x / 70 + 0.6) - 2 * math.sin(x / 23));
    }
    meadow
      ..lineTo(w, size.height)
      ..close();
    canvas.drawPath(
      meadow,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, hz + 4),
          Offset(0, size.height),
          [
            l.tint(const Color(0xFF20344A), const Color(0xFF6A6A48), const Color(0xFF6FA05E)),
            l.tint(const Color(0xFF182838), const Color(0xFF4A5040), const Color(0xFF58884E)),
            page,
          ],
          const [0, 0.45, 1],
        ),
    );
    paintGrass(canvas, l, w, hz + 14, hz + 10 + land * 0.55, (w / 3.4).round());
  }

  @override
  bool shouldRepaint(VillageHillPainter old) => old.page != page || old.land != land;
}

/// A page whose first item is a scene that reaches up behind the status bar. Once the scene has
/// scrolled away, a strip of the page's colour keeps the status bar readable.
class ScenePage extends StatefulWidget {
  const ScenePage({
    super.key,
    required this.scene,
    this.ground,
    required this.children,
    this.onRefresh,
    this.toEdge = false,
  });

  final Widget scene;

  /// Behind the children, where they end before the page does.
  final Widget? ground;
  final List<Widget> children;
  final Future<void> Function()? onRefresh;

  /// The last child is a picture that goes on behind the floating bar by itself.
  final bool toEdge;

  @override
  State<ScenePage> createState() => _ScenePageState();
}

class _ScenePageState extends State<ScenePage> {
  final _scene = GlobalKey();
  final _scroll = ScrollController();
  final _past = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_look);
  }

  void _look() {
    // No size: so far up that the list has dropped it.
    final tall = _scene.currentContext?.size?.height ?? 0;
    _past.value = _scroll.offset > tall - MediaQuery.paddingOf(context).top - 24;
  }

  @override
  void dispose() {
    _scroll.dispose();
    _past.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    final top = safe.top;
    final refresh = widget.onRefresh;
    final list = ListView(
      controller: _scroll,
      padding: EdgeInsets.only(bottom: widget.toEdge ? 0 : 32 + safe.bottom), // clear of the floating bar
      children: [
        NightTheme(child: KeyedSubtree(key: _scene, child: widget.scene)),
        ...widget.children,
      ],
    );
    return Stack(
      children: [
        if (widget.ground != null) Positioned.fill(child: widget.ground!),
        Positioned.fill(
          // Its own material: taps show above the ground, words without a colour take the page's.
          child: Material(
            type: MaterialType.transparency,
            child: refresh == null ? list : RefreshIndicator(edgeOffset: top, onRefresh: refresh, child: list),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: top,
          child: IgnorePointer(
            child: ValueListenableBuilder<bool>(
              valueListenable: _past,
              builder: (context, past, child) => AnimatedOpacity(
                opacity: past ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                child: child,
              ),
              child: ColoredBox(color: Theme.of(context).scaffoldBackgroundColor),
            ),
          ),
        ),
      ],
    );
  }
}
