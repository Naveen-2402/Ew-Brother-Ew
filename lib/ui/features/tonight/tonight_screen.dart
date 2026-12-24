import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../core/native_bridge.dart';
import '../../../data/settings_keys.dart';
import '../../../domain/cities.dart';
import '../../../domain/models.dart';
import '../../../domain/sky.dart';
import '../../app_controller.dart';
import '../../core/theme.dart';
import '../focus/scene_tools.dart';
import '../play/game_scene.dart';
import 'city_sheet.dart';
import 'sky_now.dart';
import 'star_chart.dart';
import 'village_sky.dart';

void openTonight(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TonightScreen()));

StarMap? _map;

/// The star list, read once.
Future<StarMap> _loadStars() async => _map ??= StarMap.parse(await rootBundle.loadString('assets/sky/stars.txt'));

/// The real sky over the user's place: now, or by day as it will be this evening. Two looks
/// (Settings): over the village, turned by pointing the phone or with a finger, or the whole sky as
/// an old chart. A tap on a light or a name says what it is and where it goes. Everything is worked
/// out on the phone.
class TonightScreen extends StatelessWidget {
  const TonightScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final (here, city, look) = context.select<AppController, (String, String, TonightLook)>(
      (a) => (a.settings.skyHere, a.settings.skyCity, a.settings.tonightLook),
    );
    return NightTheme(
      child: _Tonight(place: skyPlace(here, city), here: here.isNotEmpty, chart: look == TonightLook.chart),
    );
  }
}

class _Tonight extends StatefulWidget {
  const _Tonight({required this.place, required this.here, required this.chart});

  /// null: not known yet, a guess is shown.
  final City? place;

  /// [place] is where the phone is.
  final bool here;

  /// The old star map instead of the sky over the village.
  final bool chart;

  @override
  State<_Tonight> createState() => _TonightState();
}

class _TonightState extends State<_Tonight> with GameLoop<_Tonight> {
  final _camera = SkyCamera();
  final _words = SkyWords();
  final _around = Surroundings.paint();
  final _facing = ValueNotifier<String>('');
  StarMap _stars = _map ?? const StarMap([], []);
  late SkyNow _now;

  /// It is dark: the sky goes on with the clock.
  bool _live = false;

  /// What was tapped: a [Wanderer], [Star] or [Constellation].
  Object? _chosen;
  ({String title, String kind, String where})? _about;

  /// Turning on after the finger is lifted, degrees a second.
  Offset _swing = Offset.zero;

  /// On the way to this direction.
  ({double compass, double height})? _aim;
  double _zoomed = 1;

  Timer? _clock;

  // Pointing the phone.
  late final AppLifecycleListener _life;
  StreamSubscription<List<double>>? _turns;

  /// This phone can tell where it points.
  bool _canPoint = false;

  /// The user wants to point (until a finger drags the sky).
  bool _pointing = true;

  /// The compass is unsure.
  bool _unsure = false;

  /// The way the phone looks and the way its top points: where the picture is, and where it goes.
  (Vec, Vec)? _pose;
  (Vec, Vec) _goal = (const Vec(0, 1, 0), const Vec(0, 0, 1));

  /// Degrees from compass north to true north, and what the user put right on top.
  double _north = 0;
  double _fix = 0;

  /// px a finger has moved since it came down.
  double _dragged = 0;

  City get _city => widget.place ?? guessCity(DateTime.now().timeZoneOffset);

  @override
  void initState() {
    super.initState();
    _arrive();
    _listen();
    _life = AppLifecycleListener(onShow: _listen, onHide: _stopListening);
    WidgetsBinding.instance.addPostFrameCallback((_) => _findHere());
    // The sky goes on with the clock.
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      final city = _city;
      if (_live || Sky(DateTime.now(), city.lat, city.lon).isDark) setState(_settle);
    });
    if (_stars.stars.isEmpty) {
      _loadStars().then((s) {
        if (!mounted) return;
        setState(() {
          _stars = s;
          _now = SkyNow(s, _now.sky);
        });
        wake();
      });
    }
  }

  @override
  void didUpdateWidget(_Tonight old) {
    super.didUpdateWidget(old);
    final (a, b) = (widget.place, old.place);
    if (a?.lat == b?.lat && a?.lon == b?.lon) return;
    _arrive();
    _listen();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TickerMode.valuesOf(context).enabled) {
      wake();
    } else {
      rest();
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    _life.dispose();
    _stopListening();
    _words.dispose();
    _around.dispose();
    _facing.dispose();
    super.dispose();
  }

  /// In a city: look at the best thing there is.
  void _arrive() {
    _settle();
    final best = _now.up.isEmpty ? null : _now.up.firstWhere((w) => w.isPlanet, orElse: () => _now.up.first);
    final at = best == null ? null : _now.wanderers[best]!;
    if (!_camera.held) {
      _camera
        ..compass = at?.compass ?? 90
        ..height = _heightFor(at?.height ?? 0);
    }
    _facing.value = compassName(_camera.compass);
    _swing = Offset.zero;
    _aim = null;
    _chosen = null;
    _about = null;
  }

  /// The sky of the moment to show.
  void _settle() {
    final city = _city;
    final now = DateTime.now();
    final at = Sky.nextDark(now, city.lat, city.lon);
    _live = at == now;
    _now = SkyNow(_stars, Sky(at, city.lat, city.lon));
  }

  /// Low things need the horizon in the picture.
  static double _heightFor(double height) => height.clamp(36.0, 84.0);

  void _face() => _facing.value = compassName(_camera.compass);

  /// Follow the phone from now on.
  void _listen() {
    _stopListening();
    if (widget.chart) return;
    final city = _city;
    _turns = context.read<NativeBridge>().pointing(city.lat, city.lon).listen(
      _onTurn,
      onError: (Object _) {
        if (!mounted) return;
        setState(() {
          _canPoint = false;
          _camera.held = false;
        });
      },
    );
  }

  void _stopListening() {
    _turns?.cancel();
    _turns = null;
  }

  void _onTurn(List<double> n) {
    if (!mounted || n.length < 8) return;
    _goal = (Vec(n[0], n[1], n[2]), Vec(n[3], n[4], n[5]));
    _north = n[6];
    final unsure = n[7] > 0;
    final held = _pointing;
    if (!_canPoint || unsure != _unsure || held != _camera.held) {
      setState(() {
        _canPoint = true;
        _unsure = unsure;
        _camera.held = held;
      });
    }
    if (!held) return;
    final pose = _pose;
    if (pose == null || pose.$1.awayFrom(_goal.$1) > 0.1 || pose.$2.awayFrom(_goal.$2) > 0.1) wake();
  }

  /// Point again, after a finger turned the sky.
  void _point() {
    HapticFeedback.selectionClick();
    setState(() {
      _pointing = true;
      _camera.held = true;
      _pose = null;
      _swing = Offset.zero;
      _aim = null;
    });
    wake();
  }

  /// The finger takes over.
  void _letGo() => setState(() {
        _pointing = false;
        _camera.held = false;
        _pose = null;
      });

  /// The user points at [thing] for real: what the compass got wrong is put right.
  void _putRight(Object thing) {
    HapticFeedback.mediumImpact();
    _fix = (_fix + _now.whereabouts(thing).compass - _camera.compass + 540) % 360 - 180;
    wake();
  }

  /// Only with something that stands in the real sky now, and not overhead, where a compass
  /// direction says little.
  bool get _canPutRight {
    final it = _chosen;
    return _camera.held && _live && (it is Wanderer || it is Star) && _now.whereabouts(it!).height < 70;
  }

  String get _hint {
    if (widget.chart) return 'Pinch to look closer. Tap a light to learn what it is.';
    if (!_camera.held) return 'Drag to look around. Tap a light to learn what it is.';
    if (_unsure) return 'The compass is unsure. Move the phone in a figure eight.';
    return 'Point the phone at the sky. Tap a light to learn what it is.';
  }

  /// One frame of following the phone. Returns whether the picture is still on its way.
  bool _follow(double dt) {
    var pose = _pose;
    if (pose == null) {
      // From where the picture is now, in the phone's own north.
      final turn = _north + _fix;
      final from = SkyCamera()
        ..compass = _camera.compass - turn
        ..height = _camera.height
        ..roll = _camera.roll;
      pose = from.stance;
    }
    final k = still ? 1.0 : 1 - math.exp(-dt * 11);
    Vec nearer(Vec a, Vec b) => Vec(a.x + (b.x - a.x) * k, a.y + (b.y - a.y) * k, a.z + (b.z - a.z) * k).unit;
    pose = (nearer(pose.$1, _goal.$1), nearer(pose.$2, _goal.$2));
    _pose = pose;
    _camera.hold(pose.$1, pose.$2, _north + _fix);
    _face();
    return pose.$1.awayFrom(_goal.$1) > 0.05 || pose.$2.awayFrom(_goal.$2) > 0.05;
  }

  @override
  bool step(double dt) {
    if (_camera.held) return _follow(dt);
    // Let go while it leaned: back to level.
    if (_camera.roll != 0) {
      _camera.roll = _camera.roll.abs() < 0.004 ? 0 : _camera.roll * math.exp(-dt * 9);
      if (_aim == null && _swing == Offset.zero) return true;
    }
    final aim = _aim;
    if (aim != null) {
      final turn = (aim.compass - _camera.compass + 540) % 360 - 180;
      final lift = aim.height - _camera.height;
      if (turn.abs() < 0.05 && lift.abs() < 0.05) {
        _aim = null;
      } else {
        final k = math.min(1.0, dt * 4.5);
        _camera
          ..compass += turn * k
          ..height += lift * k;
      }
    } else if (_swing != Offset.zero) {
      _camera
        ..compass += _swing.dx * dt
        ..height += _swing.dy * dt;
      _swing *= math.exp(-dt * 3.2);
      if (_swing.distance < 0.6) _swing = Offset.zero;
    } else {
      return false;
    }
    _camera.clamp();
    _face();
    return true;
  }

  /// [move] px on the screen as degrees.
  Offset _turn(Offset move, double width) {
    final pace = _camera.pace(width);
    // Higher up a circle around the user is smaller.
    final round = math.max(0.35, math.cos(_camera.height * math.pi / 180));
    return Offset(-move.dx / pace / round, move.dy / pace);
  }

  void _choose(Object? thing, {bool turn = false}) {
    if (thing != null) HapticFeedback.selectionClick();
    setState(() {
      _chosen = thing;
      _about = thing == null ? null : _tell(thing);
    });
    // While pointing, an arrow shows the way instead.
    if (thing != null && turn && !_camera.held) {
      final v = _now.whereabouts(thing);
      _swing = Offset.zero;
      _aim = (compass: v.compass, height: _heightFor(v.height));
    }
    wake();
  }

  ({String title, String kind, String where}) _tell(Object thing) {
    final sky = _now.sky;
    final v = _now.whereabouts(thing);
    final sets = sky.turns(switch (thing) {
      Wanderer() => (t) => placeOf(thing, t),
      Star() => (_) => thing.at,
      _ => (_) => (thing as Constellation).middle,
    });
    final where = '${whereIs(v)}. ${sets == null ? 'Never sets here' : 'Sets at ${formatTime(sets)}'}';
    return switch (thing) {
      Wanderer.moon => (title: moonName(sky.at), kind: 'In ${houseOf(Wanderer.moon, sky.at)}', where: where),
      Wanderer() => (title: thing.label, kind: 'Planet in ${houseOf(thing, sky.at)}', where: where),
      Star() => () {
          final h = _stars.house(thing.house);
          final home = h == null ? '' : ' in ${h.name}, ${h.meaning}';
          return (
            title: thing.name.isEmpty ? 'A star${h == null ? '' : ' in ${h.name}'}' : thing.name,
            kind: thing.name.isEmpty ? (h == null ? 'It has no common name' : 'In ${h.name}, ${h.meaning}') : 'Star$home',
            where: where,
          );
        }(),
      _ => () {
          final h = thing as Constellation;
          return (title: h.name, kind: 'Constellation, ${h.meaning}', where: where);
        }(),
    };
  }

  Future<void> _pickCity() async {
    final app = context.read<AppController>();
    final pick = await pickCity(context, widget.here ? '' : app.settings.skyCity);
    if (pick == null || !mounted) return;
    final city = pick.city;
    if (city != null) {
      await app.remember({SettingsKeys.skyCity: city.name, SettingsKeys.skyHere: ''});
      return;
    }
    final status = await _useHere(ask: true);
    if (!mounted || status == 'ok') return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          switch (status) {
            'denied' => 'Location is not allowed. You can pick a city instead.',
            'off' => 'Location is switched off on this phone. You can pick a city instead.',
            _ => 'Your place was not found. Try again, or pick a city.',
          },
        ),
      ),
    );
  }

  /// Opened: the first time ask for the place, later look quietly whether the phone has moved.
  Future<void> _findHere() async {
    if (!mounted) return;
    final app = context.read<AppController>();
    if (!app.settings.skyAsked) {
      await app.remember({SettingsKeys.skyAsked: '1'});
      if (!mounted) return;
      await _useHere(ask: true);
    } else if (widget.here) {
      await _useHere(ask: false);
    }
  }

  Future<String> _useHere({required bool ask}) async {
    final app = context.read<AppController>();
    final at = await context.read<NativeBridge>().locate(ask: ask);
    if (at.status == 'ok') {
      final text = placeText(at.lat, at.lon);
      if (text != app.settings.skyHere) await app.remember({SettingsKeys.skyHere: text});
    }
    return at.status;
  }

  @override
  Widget build(BuildContext context) {
    final chart = widget.chart;
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: const Color(0xFF0A1030),
      body: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          return Stack(
            fit: StackFit.expand,
            children: [
              Semantics(
                label: 'The sky. ${_now.up.isEmpty ? 'No moon or planets up' : 'Up: ${_now.up.map((w) => w.label).join(', ')}'}',
                child: chart ? _chart(size, pad) : _village(size, pad.top + 68),
              ),
              Positioned(left: 4, right: 12, top: pad.top + 8, child: _head(chart)),
              Positioned(
                left: 12,
                right: 12,
                bottom: pad.bottom + 12,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (!chart && _canPoint && !_camera.held) ...[
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          backgroundColor: const Color(0xE6141230),
                          foregroundColor: EwColors.dark.text,
                        ),
                        onPressed: _point,
                        icon: const Icon(Icons.explore_outlined, size: 20),
                        label: const Text('Point the phone'),
                      ),
                      const SizedBox(height: 8),
                    ],
                    SizedBox(
                      width: double.infinity,
                      child: _Card(
                        up: _now.up,
                        chosen: _chosen,
                        about: _about,
                        hint: _hint,
                        onPick: (w) => _choose(w, turn: true),
                        onHere: _canPutRight ? () => _putRight(_chosen!) : null,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _village(Size size, double top) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onScaleStart: (_) {
          _zoomed = _camera.zoom;
          _swing = Offset.zero;
          _aim = null;
          _dragged = 0;
        },
        onScaleUpdate: (d) {
          if (_camera.held) {
            // Two fingers only look closer; one that really drags takes over.
            if (d.pointerCount == 1) _dragged += d.focalPointDelta.distance;
            if (_dragged < 24) {
              _camera
                ..zoom = _zoomed * d.scale
                ..clampZoom();
              wake();
              return;
            }
            _letGo();
          }
          final by = _turn(d.focalPointDelta, size.width);
          _camera
            ..compass += by.dx
            ..height += by.dy
            ..zoom = _zoomed * d.scale
            ..clamp();
          _face();
          wake();
        },
        onScaleEnd: (d) {
          if (still || _camera.held || d.pointerCount > 0) return;
          _swing = _turn(d.velocity.pixelsPerSecond, size.width);
          wake();
        },
        onTapUp: (d) => _choose(_now.touched(d.localPosition, _camera.lens(size))),
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: VillageSkyPainter(
              now: _now,
              camera: _camera,
              around: _around,
              words: _words,
              chosen: _chosen,
              time: () => time,
              top: top,
              repaint: frame,
            ),
          ),
        ),
      );

  Widget _chart(Size size, EdgeInsets pad) {
    final disc = ChartFrame.fit(size, pad.top + 84, size.height - pad.bottom - 176);
    return InteractiveViewer(
      maxScale: 4,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) => _choose(_now.touched(d.localPosition, disc.place, reach: 16)),
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: StarChartPainter(now: _now, frame: disc, words: _words, chosen: _chosen),
          ),
        ),
      ),
    );
  }

  Widget _head(bool chart) {
    final city = widget.place;
    final set = city != null;
    final when = _live ? 'Now' : 'At ${formatTime(_now.sky.at)}';
    return Row(
      children: [
        IconButton(
          tooltip: 'Back',
          color: EwColors.dark.text,
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Tonight', maxLines: 1, overflow: TextOverflow.ellipsis, style: skyText(24, 720, height: 1.15)),
              _Facing(facing: _facing, when: when, chart: chart),
            ],
          ),
        ),
        const SizedBox(width: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 160),
          child: TextButton.icon(
            style: TextButton.styleFrom(
              backgroundColor: const Color(0x99130E22),
              foregroundColor: set ? EwColors.dark.text : EwColors.dark.warn,
            ),
            onPressed: _pickCity,
            icon: Icon(widget.here ? Icons.my_location_rounded : Icons.place_outlined, size: 18),
            label: Text(city?.name ?? 'Set your city', maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
      ],
    );
  }
}

class _Facing extends StatelessWidget {
  const _Facing({required this.facing, required this.when, required this.chart});

  final ValueListenable<String> facing;
  final String when;
  final bool chart;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: facing,
        builder: (context, way, _) => Text(
          chart ? '$when, the whole sky' : '$when, facing $way',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: skyText(13, 520, height: 1.3),
        ),
      );
}

/// What is up (a tap turns the sky to it), and what was tapped.
class _Card extends StatelessWidget {
  const _Card({
    required this.up,
    required this.chosen,
    required this.about,
    required this.hint,
    required this.onPick,
    required this.onHere,
  });

  final List<Wanderer> up;
  final Object? chosen;
  final ({String title, String kind, String where})? about;

  /// What to do, while nothing is picked.
  final String hint;
  final ValueChanged<Wanderer> onPick;

  /// The phone points at the picked thing in the real sky. null: not asked.
  final VoidCallback? onHere;

  @override
  Widget build(BuildContext context) {
    final it = about;
    final c = context.ew;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: const Color(0xE6141230),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x1AFFFFFF)),
      ),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        alignment: Alignment.bottomCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(it?.title ?? (up.isEmpty ? 'A night for the stars' : 'Up in the sky'), style: context.type.titleMedium),
            const SizedBox(height: 2),
            Text(
              it == null ? hint : '${it.kind}\n${it.where}',
              style: context.type.bodySmall?.copyWith(color: c.text.withValues(alpha: 0.86), height: 1.4),
            ),
            if (it != null && onHere != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'A little off? Put the ring on the real one, then tap.',
                      style: context.type.bodySmall?.copyWith(color: c.text.withValues(alpha: 0.86)),
                    ),
                  ),
                  TextButton(onPressed: onHere, child: const Text("It's here")),
                ],
              ),
            if (up.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final w in up)
                    ChoiceChip(
                      label: Text(w.label),
                      selected: chosen == w,
                      showCheckmark: false,
                      onSelected: (_) => onPick(w),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
