import 'dart:math' as math;

/// The real sky, worked out on the phone: where the sun, the moon, the planets and the stars stand
/// for a place and a moment. Pure maths, good to about a tenth of a degree from 1800 to 2050.

const _rad = math.pi / 180;

/// A direction of length 1. For the stars: x to the spring point, z to the pole star. For a
/// watcher on the ground: x east, y north, z up.
class Vec {
  const Vec(this.x, this.y, this.z);

  /// From right ascension and declination (degrees).
  factory Vec.at(double ra, double dec) =>
      Vec(math.cos(dec * _rad) * math.cos(ra * _rad), math.cos(dec * _rad) * math.sin(ra * _rad), math.sin(dec * _rad));

  final double x;
  final double y;
  final double z;

  Vec operator +(Vec o) => Vec(x + o.x, y + o.y, z + o.z);
  Vec operator -(Vec o) => Vec(x - o.x, y - o.y, z - o.z);
  Vec operator -() => Vec(-x, -y, -z);
  double dot(Vec o) => x * o.x + y * o.y + z * o.z;

  Vec get unit {
    final l = math.sqrt(dot(this));
    return l == 0 ? this : Vec(x / l, y / l, z / l);
  }

  /// Degrees between two directions.
  double awayFrom(Vec o) => math.acos(unit.dot(o.unit).clamp(-1.0, 1.0)) / _rad;

  /// Height over the horizon, degrees (for a watcher's direction).
  double get height => math.asin(z.clamp(-1.0, 1.0)) / _rad;

  /// Compass direction, degrees from north through east.
  double get compass => (math.atan2(x, y) / _rad + 360) % 360;
}

/// What moves among the stars.
enum Wanderer {
  sun('Sun'),
  moon('Moon'),
  mercury('Mercury'),
  venus('Venus'),
  mars('Mars'),
  jupiter('Jupiter'),
  saturn('Saturn');

  const Wanderer(this.label);

  final String label;

  bool get isPlanet => index > 1;

  /// What can be seen at night, the brightest first.
  static const night = [moon, venus, jupiter, mars, saturn, mercury];
}

/// Days since noon of 1 January 2000 (UTC).
double skyDays(DateTime at) => (at.millisecondsSinceEpoch - 946728000000) / 86400000;

/// Orbits: size, stretch, tilt, place, nearest point and crossing point, each with its change in a
/// century. From NASA JPL, "Approximate positions of the planets", 1800 to 2050.
const _orbits = <Wanderer?, List<double>>{
  null: [
    1.00000261, 0.00000562, 0.01671123, -0.00004392, -0.00001531, -0.01294668, //
    100.46457166, 35999.37244981, 102.93768193, 0.32327364, 0, 0,
  ],
  Wanderer.mercury: [
    0.38709927, 0.00000037, 0.20563593, 0.00001906, 7.00497902, -0.00594749, //
    252.25032350, 149472.67411175, 77.45779628, 0.16047689, 48.33076593, -0.12534081,
  ],
  Wanderer.venus: [
    0.72333566, 0.00000390, 0.00677672, -0.00004107, 3.39467605, -0.00078890, //
    181.97909950, 58517.81538729, 131.60246718, 0.00268329, 76.67984255, -0.27769418,
  ],
  Wanderer.mars: [
    1.52371034, 0.00001847, 0.09339410, 0.00007882, 1.84969142, -0.00813131, //
    -4.55343205, 19140.30268499, -23.94362959, 0.44441088, 49.55953891, -0.29257343,
  ],
  Wanderer.jupiter: [
    5.20288700, -0.00011607, 0.04838624, -0.00013253, 1.30439695, -0.00183714, //
    34.39644051, 3034.74612775, 14.72847983, 0.21252668, 100.47390909, 0.20469106,
  ],
  Wanderer.saturn: [
    9.53667594, -0.00125060, 0.05386179, -0.00050991, 2.48599187, 0.00193609, //
    49.95424423, 1222.49362201, 92.59887831, -0.41897216, 113.66242448, -0.28867794,
  ],
};

/// Where a planet (null: the earth) is, seen from the sun.
Vec _orbit(Wanderer? w, double days) {
  final e = _orbits[w]!;
  final t = days / 36525;
  double q(int i) => e[i] + e[i + 1] * t;
  final size = q(0);
  final stretch = q(2);
  final tilt = q(4) * _rad;
  final crossing = q(10) * _rad;
  final nearest = q(8) * _rad - crossing;
  final mean = ((q(6) - q(8)) % 360) * _rad;
  var a = mean;
  for (var i = 0; i < 8; i++) {
    a -= (a - stretch * math.sin(a) - mean) / (1 - stretch * math.cos(a));
  }
  final x = size * (math.cos(a) - stretch);
  final y = size * math.sqrt(1 - stretch * stretch) * math.sin(a);
  final (cn, sn) = (math.cos(nearest), math.sin(nearest));
  final (cc, sc) = (math.cos(crossing), math.sin(crossing));
  final (ct, st) = (math.cos(tilt), math.sin(tilt));
  return Vec(
    (cn * cc - sn * sc * ct) * x - (sn * cc + cn * sc * ct) * y,
    (cn * sc + sn * cc * ct) * x - (sn * sc - cn * cc * ct) * y,
    sn * st * x + cn * st * y,
  );
}

/// The moon's longitude and latitude on the path of the sun, degrees (the main terms of Meeus,
/// Astronomical Algorithms, chapter 47).
(double, double) moonPlace(double days) {
  final t = days / 36525;
  double s(double a) => math.sin(a * _rad);
  final d = 297.8501921 + 445267.1114034 * t;
  final sun = 357.5291092 + 35999.0502909 * t;
  final m = 134.9633964 + 477198.8675055 * t;
  final f = 93.2720950 + 483202.0175233 * t;
  final lon = 218.3164477 +
      481267.88123421 * t +
      6.288774 * s(m) +
      1.274027 * s(2 * d - m) +
      0.658314 * s(2 * d) +
      0.213618 * s(2 * m) -
      0.185116 * s(sun) -
      0.114332 * s(2 * f) +
      0.058793 * s(2 * d - 2 * m) +
      0.057066 * s(2 * d - sun - m) +
      0.053322 * s(2 * d + m) +
      0.045758 * s(2 * d - sun) -
      0.040923 * s(sun - m) -
      0.034720 * s(d) -
      0.030383 * s(sun + m);
  final lat = 5.128122 * s(f) +
      0.280602 * s(m + f) +
      0.277693 * s(m - f) +
      0.173237 * s(2 * d - f) +
      0.055413 * s(2 * d - m + f) +
      0.046271 * s(2 * d - m - f) +
      0.032573 * s(2 * d + f) +
      0.017198 * s(2 * m + f);
  return (lon % 360, lat);
}

/// The direction of [w] along the path of the sun, from the middle of the earth.
Vec _ecliptic(Wanderer w, double days) {
  switch (w) {
    case Wanderer.sun:
      return (-_orbit(null, days)).unit;
    case Wanderer.moon:
      final (lon, lat) = moonPlace(days);
      return Vec.at(lon - 1.39697 * days / 36525, lat); // to the stars' year 2000
    default:
      return (_orbit(w, days) - _orbit(null, days)).unit;
  }
}

/// The direction of [w] among the stars.
Vec placeOf(Wanderer w, DateTime at) {
  final v = _ecliptic(w, skyDays(at));
  const tilt = 23.43928 * _rad;
  return Vec(v.x, v.y * math.cos(tilt) - v.z * math.sin(tilt), v.y * math.sin(tilt) + v.z * math.cos(tilt));
}

/// The constellation [w] stands in, from its place on the path of the sun.
String houseOf(Wanderer w, DateTime at) {
  final v = _ecliptic(w, skyDays(at));
  final lon = (math.atan2(v.y, v.x) / _rad + 360) % 360;
  const from = [
    (29.0, 'Aries'),
    (53.5, 'Taurus'),
    (90.1, 'Gemini'),
    (118.0, 'Cancer'),
    (138.0, 'Leo'),
    (173.9, 'Virgo'),
    (217.8, 'Libra'),
    (241.1, 'Scorpius'),
    (247.7, 'Ophiuchus'),
    (266.3, 'Sagittarius'),
    (299.7, 'Capricornus'),
    (327.6, 'Aquarius'),
    (351.6, 'Pisces'),
  ];
  var name = 'Pisces';
  for (final (start, n) in from) {
    if (lon >= start) name = n;
  }
  return name;
}

/// How much of the moon is lit (0 to 1) and whether it is growing.
({double lit, bool growing}) moonPhase(DateTime at) {
  final days = skyDays(at);
  final sun = _ecliptic(Wanderer.sun, days);
  final moon = _ecliptic(Wanderer.moon, days);
  final ahead = math.atan2(sun.x * moon.y - sun.y * moon.x, sun.x * moon.x + sun.y * moon.y);
  return (lit: (1 - sun.dot(moon)) / 2, growing: ahead > 0);
}

String moonName(DateTime at) {
  final (:lit, :growing) = moonPhase(at);
  if (lit < 0.02) return 'New moon';
  if (lit > 0.98) return 'Full moon';
  if ((lit - 0.5).abs() < 0.06) return 'Half moon, ${growing ? 'growing' : 'shrinking'}';
  return '${lit < 0.5 ? 'Thin' : 'Bright'} moon, ${growing ? 'growing' : 'shrinking'}';
}

/// The sky over one place ([lat], [lon] in degrees) at one moment.
class Sky {
  Sky(this.at, this.lat, this.lon) {
    final days = skyDays(at);
    // The turn of the earth, measured against the stars of the year 2000.
    final turn = 2 * math.pi * ((0.7790572732640 + 1.00273781191135448 * days) % 1) + lon * _rad;
    _ct = math.cos(turn);
    _st = math.sin(turn);
    _cp = math.cos(lat * _rad);
    _sp = math.sin(lat * _rad);
  }

  final DateTime at;
  final double lat;
  final double lon;
  late final double _ct;
  late final double _st;
  late final double _cp;
  late final double _sp;

  /// From among the stars to a watcher on the ground.
  Vec seen(Vec v) {
    final x = v.x * _ct + v.y * _st;
    return Vec(-v.x * _st + v.y * _ct, -x * _sp + v.z * _cp, x * _cp + v.z * _sp);
  }

  Vec of(Wanderer w) {
    final v = seen(placeOf(w, at));
    if (w != Wanderer.moon) return v;
    // The moon is so near that it stands lower from the ground than from the middle of the earth.
    return (v - const Vec(0, 0, 0.0166)).unit;
  }

  bool isUp(Wanderer w) => of(w).z > 0;

  /// Dark enough for the brighter stars.
  bool get isDark => of(Wanderer.sun).height < -6;

  /// When the sky is worth a look: now if it is dark, else the coming evening. Where the sun
  /// doesn't go down far enough, [now].
  static DateTime nextDark(DateTime now, double lat, double lon) {
    if (Sky(now, lat, lon).isDark) return now;
    for (var m = 5; m < 1440; m += 5) {
      final t = now.add(Duration(minutes: m));
      if (Sky(t, lat, lon).isDark) return t;
    }
    return now;
  }

  /// Noon by the sun on [day], in the middle of the light.
  static DateTime _noon(DateTime day, double lon) =>
      DateTime.utc(day.year, day.month, day.day, 12).subtract(Duration(minutes: (lon * 4).round())).toLocal();

  /// The evening's date of the night that [at] belongs to (by day: the coming one).
  static DateTime nightOf(DateTime at, double lon) {
    final t = at.toUtc().add(Duration(minutes: (lon * 4).round())).subtract(const Duration(hours: 12));
    return DateTime(t.year, t.month, t.day);
  }

  /// The dark hours of the night after [day]; where it never gets dark the six hours around midnight.
  static ({DateTime from, DateTime to}) night(DateTime day, double lat, double lon) {
    final noon = _noon(day, lon);
    final from = nextDark(noon, lat, lon);
    if (!Sky(from, lat, lon).isDark) return (from: noon.add(const Duration(hours: 9)), to: noon.add(const Duration(hours: 15)));
    final end = noon.add(const Duration(days: 1));
    var to = from;
    for (var t = from; t.isBefore(end) && Sky(t, lat, lon).isDark; t = t.add(const Duration(minutes: 5))) {
      to = t;
    }
    return (from: from, to: to);
  }

  /// When what stands at [place] goes down next (or comes up, if it is down now), within a day.
  /// null: it never does here.
  DateTime? turns(Vec Function(DateTime t) place) {
    double high(DateTime t) => Sky(t, lat, lon).seen(place(t)).z;
    final up = high(at) > 0;
    const pace = 10;
    for (var m = pace; m <= 1500; m += pace) {
      if (high(at.add(Duration(minutes: m))) > 0 == up) continue;
      var from = m - pace;
      var to = m;
      while (to - from > 1) {
        final mid = (from + to) ~/ 2;
        if (high(at.add(Duration(minutes: mid))) > 0 == up) {
          from = mid;
        } else {
          to = mid;
        }
      }
      return at.add(Duration(minutes: to));
    }
    return null;
  }
}

/// "Low in the east", "High in the south", "Right overhead".
String whereIs(Vec v) {
  final h = v.height;
  if (h > 75) return 'Right overhead';
  return '${h < 20 ? 'Low' : h < 50 ? 'Halfway up' : 'High'} in the ${compassName(v.compass)}';
}

String compassName(double degrees) => const [
      'north',
      'north-east',
      'east',
      'south-east',
      'south',
      'south-west',
      'west',
      'north-west',
    ][((degrees + 22.5) % 360) ~/ 45];

/// A star of the map.
class Star {
  const Star(this.at, this.mag, this.tone, this.house, this.name);

  final Vec at;

  /// Brightness: the smaller, the brighter (Sirius -1.4, the faintest one can see 6).
  final double mag;

  /// 0 blue to 4 red.
  final int tone;

  /// Its constellation's short name, for the brighter ones. Or empty.
  final String house;

  /// Or empty.
  final String name;
}

class Constellation {
  const Constellation(this.id, this.name, this.meaning, this.rank, this.lines, this.middle);

  final String id;
  final String name;
  final String meaning;

  /// 1 easy to find to 3 faint.
  final int rank;
  final List<List<Vec>> lines;
  final Vec middle;
}

/// The stars and constellations of assets/sky/stars.txt (how it is written stands in the file).
class StarMap {
  const StarMap(this.stars, this.houses);

  factory StarMap.parse(String text) {
    final stars = <Star>[];
    final houses = <Constellation>[];
    var inHouses = false;
    for (final raw in text.split('\n')) {
      final line = raw.trimRight();
      if (line.isEmpty || line.startsWith('#') || line.startsWith('*')) continue;
      if (line.startsWith('+')) {
        inHouses = true;
        continue;
      }
      final p = line.split('|');
      if (!inHouses) {
        final n = p[0].split(' ').map(int.parse).toList(growable: false);
        stars.add(Star(Vec.at(n[0] / 100, n[1] / 100), n[2] / 100, n[3], p.length > 1 ? p[1] : '', p.length > 2 ? p[2] : ''));
        continue;
      }
      final lines = [
        for (final part in p[4].split(';')) _points(part.split(' ').map(int.parse).toList(growable: false)),
      ];
      var middle = const Vec(0, 0, 0);
      for (final v in lines.expand((l) => l)) {
        middle = middle + v;
      }
      houses.add(Constellation(p[0], p[1], p[2], int.parse(p[3]), lines, middle.unit));
    }
    return StarMap(stars, houses);
  }

  static List<Vec> _points(List<int> n) => [for (var i = 0; i + 1 < n.length; i += 2) Vec.at(n[i] / 100, n[i + 1] / 100)];

  /// The brightest first.
  final List<Star> stars;
  final List<Constellation> houses;

  Constellation? house(String id) {
    for (final h in houses) {
      if (h.id == id) return h;
    }
    return null;
  }
}
