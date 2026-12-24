import 'sky.dart';
import 'sky_stories.dart';

/// The one thing worth a look tonight.
class NightThing {
  const NightThing(this.title, this.line, this.at, this.where, this.target);

  /// "The Moon beside Jupiter".
  final String title;
  final String line;

  /// The best moment; the moment asked about when that is over and it can still be seen.
  final DateTime at;

  /// "Low in the east", at that moment.
  final String where;

  /// What to look at: a [Wanderer], or a star's name or a constellation's short name.
  final Object target;
}

/// One moment of the night.
class _Moment {
  _Moment(DateTime at, double lat, double lon) : sky = Sky(at, lat, lon);

  final Sky sky;
  late final Map<Wanderer, Vec> _wanderers = {for (final w in Wanderer.values) w: sky.of(w)};

  Vec of(Wanderer w) => _wanderers[w]!;
}

class _Idea {
  const _Idea(this.title, this.line, this.at, this.target, this.place, [this.still]);

  final String title;
  final String line;
  final DateTime at;
  final Object target;
  final Vec Function(_Moment m) place;

  /// It is still to be seen then (null: as long as it is up).
  final bool Function(_Moment m)? still;
}

/// The bright stars on the way of the moon and the planets.
final _marks = {
  'Aldebaran': Vec.at(68.98, 16.51),
  'Regulus': Vec.at(152.09, 11.97),
  'Spica': Vec.at(201.30, -11.16),
  'Antares': Vec.at(247.35, -26.43),
  'Pollux': Vec.at(116.33, 28.03),
  'Pleiades': Vec.at(56.87, 24.11),
};

/// Figures that are easy to find.
final _figures = {
  'Ori': ('Orion', Vec.at(84, 0)),
  'Pleiades': ('the Seven Sisters', Vec.at(56.87, 24.11)),
  'Gem': ('the Twins', Vec.at(107, 25)),
  'Leo': ('the Lion', Vec.at(160, 15)),
  'UMa': ('the Great Bear', Vec.at(175, 55)),
  'Arcturus': ('orange Arcturus', Vec.at(213.92, 19.18)),
  'Sco': ('the Scorpion', Vec.at(253, -30)),
  'Sgr': ('the Teapot', Vec.at(283, -28)),
  'Vega': ('bright Vega', Vec.at(279.23, 38.78)),
  'Cyg': ('the Swan', Vec.at(308, 42)),
  'Peg': ('the Winged Horse', Vec.at(345, 20)),
  'Cas': ('the Queen', Vec.at(15, 60)),
  'And': ('Andromeda', Vec.at(17, 38)),
  'Cru': ('the Southern Cross', Vec.at(187, -60)),
  'Canopus': ('Canopus', Vec.at(95.99, -52.70)),
};

/// The nights with many shooting stars: the evening's month and day, the name, the figure they seem
/// to come from and where in it, and whether there are really many.
final _showers = [
  (1, 3, 'Quadrantids', 'Boo', Vec.at(230, 49), false),
  (4, 22, 'Lyrids', 'Lyr', Vec.at(272, 33), false),
  (5, 5, 'Eta Aquariids', 'Aqr', Vec.at(338, -1), false),
  (8, 12, 'Perseids', 'Per', Vec.at(48, 58), true),
  (10, 21, 'Orionids', 'Ori', Vec.at(95, 16), false),
  (11, 17, 'Leonids', 'Leo', Vec.at(152, 22), false),
  (12, 13, 'Geminids', 'Gem', Vec.at(112, 33), true),
];

/// What to look at tonight ([now] by day: this evening), the rarest thing first. On nights with
/// nothing rare a planet or an easy figure, another one each night.
NightThing nightThing(DateTime now, double lat, double lon) {
  final start = Sky.nextDark(now, lat, lon);
  final first = _Moment(start, lat, lon);
  for (final idea in _ideas(start, lat, lon)) {
    final over = idea.at.isBefore(start);
    if (over && !(idea.still?.call(first) ?? idea.place(first).height > 10)) continue;
    final at = over ? start : idea.at;
    return NightThing(idea.title, idea.line, at, whereIs(idea.place(_Moment(at, lat, lon))), idea.target);
  }
  // Late at night, or where it never gets dark: whatever stands highest.
  final (id, (name, place)) = _figures.entries
      .map((e) => (e.key, e.value))
      .reduce((a, b) => first.sky.seen(a.$2.$2).z >= first.sky.seen(b.$2.$2).z ? a : b);
  return NightThing('Find $name', storyOf(id), start, whereIs(first.sky.seen(place)), id);
}

Iterable<_Idea> _ideas(DateTime start, double lat, double lon) sync* {
  final day = Sky.nightOf(start, lon);
  final (:from, :to) = Sky.night(day, lat, lon);
  final night = [
    for (var t = from; !t.isAfter(to); t = t.add(const Duration(minutes: 10))) _Moment(t, lat, lon),
  ];
  // Before bedtime, if it can be.
  final evening = night.take(31).toList(growable: false);

  _Moment? firstOf(List<_Moment> all, bool Function(_Moment m) good) {
    for (final m in all) {
      if (good(m)) return m;
    }
    return null;
  }

  _Moment? highest(List<_Moment> all, Vec Function(_Moment m) place, double least) {
    _Moment? best;
    for (final m in all) {
      if (place(m).height > (best == null ? least : place(best).height)) best = m;
    }
    return best;
  }

  // The moon in the shadow of the earth.
  double off(_Moment m) => 180 - placeOf(Wanderer.moon, m.sky.at).awayFrom(placeOf(Wanderer.sun, m.sky.at));
  bool dimmed(_Moment m) => m.of(Wanderer.moon).height > 5 && off(m) < 0.85;
  final shadow = night.where(dimmed).toList(growable: false);
  if (shadow.isNotEmpty) {
    final deepest = shadow.reduce((a, b) => off(a) <= off(b) ? a : b);
    final whole = off(deepest) < 0.42;
    yield _Idea(
      whole ? 'The Moon turns red' : 'A bite out of the Moon',
      'An eclipse: the shadow of the Earth covers ${whole ? 'the whole' : 'part of the'} Moon. It is safe to look at.',
      deepest.sky.at,
      Wanderer.moon,
      (m) => m.of(Wanderer.moon),
      dimmed,
    );
  }

  for (final (month, date, name, figure, from, many) in _showers) {
    if (day.month != month || day.day != date) continue;
    Vec place(_Moment m) => m.sky.seen(from);
    final m = firstOf(night, (m) => place(m).height > 30) ?? highest(night, place, 15);
    if (m == null) continue;
    final bright = m.of(Wanderer.moon).height > 0 && moonPhase(m.sky.at).lit > 0.6;
    yield _Idea(
      'Shooting stars tonight',
      'The $name. Lie back and look anywhere: ${many ? 'up to one a minute' : 'one every few minutes'} where it is really dark.'
          '${bright ? ' The bright Moon hides the faint ones.' : ''}',
      m.sky.at,
      figure,
      place,
    );
  }

  // Two lights close together, the closest first.
  final close = <(double, _Idea)>[];
  void meet(String a, String b, Object target, Vec Function(_Moment m) one, Vec Function(_Moment m) two, double limit, String more) {
    bool above(_Moment m, double least) => one(m).height > least && two(m).height > least;
    final m = firstOf(evening, (m) => above(m, 20)) ?? firstOf(evening, (m) => above(m, 12));
    if (m == null) return;
    double between(_Moment m) => one(m).awayFrom(two(m));
    final apart = between(m);
    if (apart > limit) return;
    // Slow ones stay close for weeks: only their closest nights.
    for (final days in const [-3, 3]) {
      if (between(_Moment(m.sky.at.add(Duration(days: days)), lat, lon)) < apart) return;
    }
    final fingers = const ['one finger', 'two fingers', 'three fingers', 'four fingers'][(apart / 1.7).floor().clamp(0, 3)];
    close.add((
      apart / limit,
      _Idea('$a beside $b', "They stand about $fingers apart, held at arm's length.$more", m.sky.at, target, two, (m) => above(m, 8)),
    ));
  }

  final lit = moonPhase(from).lit;
  for (final (i, w) in Wanderer.night.indexed) {
    final moon = w == Wanderer.moon;
    if (moon && lit < 0.01) continue;
    Vec here(_Moment m) => m.of(w);
    for (final o in Wanderer.night.skip(i + 1)) {
      meet(moon ? 'The Moon' : w.label, o.label, o, here, (m) => m.of(o), moon ? 6 : 3.5, '');
    }
    for (final MapEntry(key: name, value: at) in _marks.entries) {
      meet(moon ? 'The Moon' : w.label, name == 'Pleiades' ? 'the Pleiades' : name, name, here, (m) => m.sky.seen(at), moon ? 4 : 2.5,
          moon ? '' : ' The planet shines steadily, the star twinkles.');
    }
  }
  close.sort((a, b) => a.$1.compareTo(b.$1));
  yield* close.map((c) => c.$2);

  Vec moon(_Moment m) => m.of(Wanderer.moon);
  double litOn(int days) => moonPhase(from.add(Duration(days: days))).lit;
  if (lit > 0.97 && lit >= litOn(-1) && lit > litOn(1)) {
    final m = firstOf(night, (m) => moon(m).height > 10);
    if (m != null) {
      yield _Idea('The full Moon', 'Up from dusk to dawn. Its dark patches are seas of old lava.', m.sky.at, Wanderer.moon, moon);
    }
  }
  if (lit > 0.005 && lit < 0.07 && moonPhase(from).growing && moon(night.first).height > 6) {
    yield _Idea('The thin new Moon', 'Low, and only for a short while. Its dark part glows softly in the light of the Earth.', from,
        Wanderer.moon, moon, (m) => moon(m).height > 4);
  }

  // Nothing rare: another one each night.
  final easy = <_Idea>[];
  for (final w in Wanderer.night.skip(1)) {
    Vec place(_Moment m) => m.of(w);
    final m = highest(evening, place, w == Wanderer.mercury ? 7 : 15);
    if (m != null) easy.add(_Idea('Find ${w.label}', storyOf(w), m.sky.at, w, place, (m) => place(m).height > 7));
  }
  for (final MapEntry(key: id, value: (name, at)) in _figures.entries) {
    Vec place(_Moment m) => m.sky.seen(at);
    final m = highest(evening, place, 35);
    if (m != null) easy.add(_Idea('Find $name', storyOf(id), m.sky.at, id, place));
  }
  final turn = DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
  for (var i = 0; i < easy.length; i++) {
    yield easy[(turn + i) % easy.length];
  }
}

/// Under which name a [Wanderer], [Star] or [Constellation] is remembered. Empty for a star
/// without a name.
String skyKey(Object thing) => switch (thing) {
      Wanderer() => thing.name,
      Star() => thing.name,
      _ => (thing as Constellation).id,
    };

/// The [Wanderer], [Star] or [Constellation] of [skyKey].
Object? skyThing(StarMap map, String key) {
  if (key.isEmpty) return null;
  for (final w in Wanderer.values) {
    if (w.name == key) return w;
  }
  final house = map.house(key);
  if (house != null) return house;
  for (final s in map.stars) {
    if (s.name == key) return s;
  }
  return null;
}

/// What was seen for real and on which day, from "jupiter=2026-12-25;Ori=2026-12-26".
Map<String, String> readSeen(String text) => {
      for (final part in text.split(';'))
        if (part.split('=') case [final key, final day] when key.isNotEmpty && DateTime.tryParse(day) != null) key: day,
    };

String writeSeen(Map<String, String> seen) => [for (final e in seen.entries) '${e.key}=${e.value}'].join(';');
