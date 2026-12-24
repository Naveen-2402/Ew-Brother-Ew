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
import '../../../domain/sky_stories.dart';
import '../../../domain/tonight.dart';
import '../../app_controller.dart';
import '../../core/theme.dart';
import '../focus/scene_tools.dart';
import '../play/game_scene.dart';
import 'city_sheet.dart';
import 'seen_sheet.dart';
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
/// an old chart. A tap on a light or a name says what it is and where it goes. The card below names
/// the one thing worth a look tonight; "Time travel" goes to any other night. Everything is worked out
/// on the phone.
class TonightScreen extends StatelessWidget {
  const TonightScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final (here, city, look, seen, remind) = context.select<AppController, (String, String, TonightLook, String, int)>(
      (a) => (a.settings.skyHere, a.settings.skyCity, a.settings.tonightLook, a.settings.skySeen, a.settings.skyRemindAt),
    );
    return NightTheme(
      child: _Tonight(
        place: skyPlace(here, city),
        here: here.isNotEmpty,
        chart: look == TonightLook.chart,
        seen: seen,
        remindAt: remind,
      ),
    );
  }
}

class _Tonight extends StatefulWidget {
  const _Tonight({required this.place, required this.here, required this.chart, required this.seen, required this.remindAt});

  /// null: not known yet, a guess is shown.
  final City? place;

  /// [place] is where the phone is.
  final bool here;

  /// The old star map instead of the sky over the village.
  final bool chart;

  /// For [readSeen].
  final String seen;

  /// Epoch millis of the reminder; 0 or past: none.
  final int remindAt;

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
  late NightThing _thing;
  late Map<String, String> _seen = readSeen(widget.seen);

  /// Time travel: the moment to show, on the night after [_day], and that night's dark hours.
  /// null: now, or this evening.
  DateTime? _when;
  DateTime _day = DateTime(2000);
  ({DateTime from, DateTime to}) _night = (from: DateTime(2000), to: DateTime(2000));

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
      if (_when == null && (_live || Sky(DateTime.now(), city.lat, city.lon).isDark)) setState(_settle);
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
    if (widget.seen != old.seen) _seen = readSeen(widget.seen);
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
    _when = null;
    _chosen = null;
    _about = null;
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
  }

  /// The sky of the moment to show.
  void _settle() {
    final city = _city;
    final now = DateTime.now();
    final at = _when ?? Sky.nextDark(now, city.lat, city.lon);
    _live = at == now;
    _now = SkyNow(_stars, Sky(at, city.lat, city.lon));
    if (_when == null) _thing = nightThing(now, city.lat, city.lon);
    if (_chosen case final it?) _about = _tell(it);
  }

  /// Time travel to [at].
  void _travel(DateTime at) {
    HapticFeedback.selectionClick();
    final city = _city;
    setState(() {
      _day = Sky.nightOf(at, city.lon);
      _night = Sky.night(_day, city.lat, city.lon);
      _when = at.isBefore(_night.from) ? _night.from : (at.isAfter(_night.to) ? _night.to : at);
      _settle();
    });
    wake();
  }

  void _comeBack() {
    HapticFeedback.selectionClick();
    setState(() {
      _when = null;
      _settle();
    });
    wake();
  }

  Future<void> _pickNight() async {
    final day = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(1900),
      lastDate: DateTime(2050, 12, 31),
      helpText: 'Maybe the night you were born?',
    );
    if (day == null || !mounted) return;
    // As far into the night as before.
    final city = _city;
    _travel(Sky.night(day, city.lat, city.lon).from.add((_when ?? _night.from).difference(_night.from)));
  }

  /// Tonight's one thing as it will stand at its best moment.
  void _showThing() {
    final it = _thing.target is Wanderer ? _thing.target : skyThing(_stars, _thing.target as String);
    if (it == null) return;
    if (_thing.at.difference(_now.sky.at).inMinutes > 4) _travel(_thing.at);
    _choose(it, turn: true);
  }

  bool get _reminds => widget.remindAt > DateTime.now().millisecondsSinceEpoch;

  /// Sets the reminder for tonight's one thing, or takes it back.
  Future<void> _remind() async {
    HapticFeedback.selectionClick();
    final app = context.read<AppController>();
    final bridge = context.read<NativeBridge>();
    if (_reminds) {
      await app.remember({SettingsKeys.skyRemindAt: '0'});
      await bridge.dataChanged();
      return;
    }
    await app.remember({
      SettingsKeys.skyRemindAt: '${_thing.at.millisecondsSinceEpoch}',
      SettingsKeys.skyRemindText: '${_thing.title}\n${_thing.where} now',
    });
    await bridge.dataChanged();
    await app.refreshPermissions();
    if (!mounted || app.permissions.notifications) return;
    await bridge.requestNotifications();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Allow notifications, or the reminder cannot show.')),
    );
  }

  /// "I saw it", or not after all.
  void _saw(Object thing) {
    HapticFeedback.mediumImpact();
    final app = context.read<AppController>();
    final key = skyKey(thing);
    final seen = {..._seen};
    if (seen.remove(key) == null) seen[key] = app.today;
    app.remember({SettingsKeys.skySeen: writeSeen(seen)});
  }

  Future<void> _showSeen() async {
    final it = await showSeen(context, _seen, _stars);
    if (it != null && mounted) _choose(it, turn: true);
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
    if (!_camera.held || !_live || !(it is Wanderer || it is Star)) return false;
    final height = _now.whereabouts(it!).height;
    return height > 0 && height < 70;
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
    final v = thing == null ? null : _now.whereabouts(thing);
    if (v != null && v.z > 0 && turn && !_camera.held) {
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
    final where = v.z > 0
        ? '${whereIs(v)}. ${sets == null ? 'Never sets here' : 'Sets at ${formatTime(sets)}'}'
        : sets == null
            ? 'It never comes up here'
            : 'Below the horizon. Comes up at ${formatTime(sets)}';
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
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 8,
                        children: [
                          if (_when == null) _pill(Icons.history_rounded, 'Time travel', () => _travel(_now.sky.at)),
                          if (!chart && _canPoint && !_camera.held) _pill(Icons.explore_outlined, 'Point the phone', _point),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    _Card(children: _when != null ? _travelPart() : (_about == null ? _thingPart() : _chosenPart())),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _pill(IconData icon, String label, VoidCallback onTap) => TextButton.icon(
        style: TextButton.styleFrom(backgroundColor: const Color(0xE6141230), foregroundColor: EwColors.dark.text),
        onPressed: onTap,
        icon: Icon(icon, size: 20),
        label: Text(label),
      );

  TextStyle? get _plain => context.type.bodySmall?.copyWith(color: context.ew.text.withValues(alpha: 0.86), height: 1.4);

  /// Nothing picked: the one thing worth a look tonight.
  List<Widget> _thingPart() {
    final it = _thing;
    final ahead = it.at.difference(DateTime.now()).inMinutes > 4;
    final where = '${it.where[0].toLowerCase()}${it.where.substring(1)}';
    return [
      Text(it.title, style: context.type.titleMedium),
      const SizedBox(height: 2),
      Text('${ahead ? formatTime(it.at) : 'Now'}, $where\n${it.line}', style: _plain),
      Wrap(
        spacing: 4,
        children: [
          if (_reminds)
            TextButton.icon(
              onPressed: _remind,
              icon: const Icon(Icons.notifications_active_rounded, size: 18),
              label: Text('Reminder at ${formatTime(DateTime.fromMillisecondsSinceEpoch(widget.remindAt))}'),
            )
          else if (ahead)
            TextButton.icon(
              onPressed: _remind,
              icon: const Icon(Icons.notifications_none_rounded, size: 18),
              label: Text('Remind me at ${formatTime(it.at)}'),
            ),
          TextButton(onPressed: _stars.stars.isEmpty ? null : _showThing, child: const Text('Show me')),
        ],
      ),
      Text(_hint, style: context.type.bodySmall?.copyWith(color: context.ew.text.withValues(alpha: 0.66))),
      ..._chips(),
    ];
  }

  /// What was tapped, with its story.
  List<Widget> _chosenPart() {
    final it = _about!;
    final thing = _chosen!;
    final key = skyKey(thing);
    final story = storyOf(thing is Wanderer ? thing : key);
    final day = _seen[key];
    return [
      _title(it.title),
      Text('${it.kind}\n${it.where}', style: _plain),
      if (story.isNotEmpty) ...[const SizedBox(height: 6), Text(story, style: _plain)],
      if (key.isNotEmpty)
        TextButton.icon(
          onPressed: () => _saw(thing),
          icon: Icon(day == null ? Icons.visibility_outlined : Icons.check_circle_rounded, size: 18),
          label: Text(day == null ? 'I saw it' : 'Seen ${formatShortDate(day, withYear: true)}'),
        ),
      if (_canPutRight)
        Row(
          children: [
            Expanded(child: Text('A little off? Put the ring on the real one, then tap.', style: _plain)),
            TextButton(onPressed: () => _putRight(thing), child: const Text("It's here")),
          ],
        ),
      ..._chips(),
    ];
  }

  /// The name of what was tapped, and a way to be done with it.
  Widget _title(String text) => Row(
        children: [
          Expanded(child: Text(text, style: context.type.titleMedium)),
          IconButton(
            tooltip: 'Close',
            visualDensity: VisualDensity.compact,
            color: context.ew.text,
            icon: const Icon(Icons.close_rounded, size: 20),
            onPressed: () => _choose(null),
          ),
        ],
      );

  /// What is up (a tap turns the sky to it), and what was seen so far.
  List<Widget> _chips() {
    final up = _now.up;
    if (up.isEmpty && _seen.isEmpty) return const [];
    return [
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          for (final w in up)
            ChoiceChip(
              label: Text(w.label),
              selected: _chosen == w,
              showCheckmark: false,
              onSelected: (on) => _choose(on ? w : null, turn: true),
            ),
          if (_seen.isNotEmpty)
            ActionChip(
              avatar: const Icon(Icons.visibility_outlined, size: 16),
              label: Text('${_seen.length} seen'),
              onPressed: _showSeen,
            ),
        ],
      ),
    ];
  }

  /// Another night: its date, the hours of the dark, and what is up then.
  List<Widget> _travelPart() {
    final (:from, :to) = _night;
    final it = _about;
    final up = _now.up.where((w) => w.isPlanet).map((w) => w.label).join(', ');
    final last = math.max(1, to.difference(from).inMinutes).toDouble();
    return [
      Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _pickNight,
                icon: const Icon(Icons.calendar_month_rounded, size: 18),
                label: Text('${weekdayShort[_day.weekday - 1]} ${_day.day} ${monthShort[_day.month - 1]} ${_day.year}'),
              ),
            ),
          ),
          TextButton(onPressed: _comeBack, child: const Text('Back to now')),
        ],
      ),
      if (it == null) Text(moonName(_now.sky.at), style: context.type.titleMedium) else _title(it.title),
      const SizedBox(height: 2),
      Text(it?.where ?? (up.isEmpty ? 'No planets up' : 'Up: $up'), style: _plain),
      Slider(
        max: last,
        value: _when!.difference(from).inMinutes.toDouble().clamp(0.0, last),
        semanticFormatterCallback: (v) => formatTime(from.add(Duration(minutes: v.round()))),
        onChanged: (v) {
          setState(() {
            _when = from.add(Duration(minutes: v.round()));
            _settle();
          });
          wake();
        },
      ),
      Row(
        children: [
          Text(formatTime(from), style: _plain),
          Expanded(child: Text(formatTime(_when!), textAlign: TextAlign.center, style: context.type.titleMedium)),
          Text(formatTime(to), style: _plain),
        ],
      ),
    ];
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
              seen: _seen,
              time: () => time,
              top: top,
              repaint: frame,
            ),
          ),
        ),
      );

  Widget _chart(Size size, EdgeInsets pad) {
    final disc = ChartFrame.fit(size, pad.top + 84, size.height - pad.bottom - 250);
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

/// Dark glass at the foot of the page.
class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        // Never over the whole sky, also with large text.
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.5),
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
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: children),
          ),
        ),
      );
}
