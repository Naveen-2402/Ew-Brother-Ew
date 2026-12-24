import 'dart:io';
import 'dart:ui' as ui;

import 'package:ew_brother_ew/domain/cities.dart';
import 'package:ew_brother_ew/domain/sky.dart';
import 'package:ew_brother_ew/ui/features/tonight/sky_now.dart';
import 'package:ew_brother_ew/ui/features/tonight/star_chart.dart';
import 'package:ew_brother_ew/ui/features/tonight/tonight_door.dart';
import 'package:ew_brother_ew/ui/features/tonight/village_sky.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The sky against published events, and the star list.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final map = StarMap.parse(File('assets/sky/stars.txt').readAsStringSync());
  final chennai = cityNamed('Chennai')!;

  double apart(Wanderer a, Wanderer b, DateTime at) => placeOf(a, at).awayFrom(placeOf(b, at));

  group('Moon and planets', () {
    test('the moon of Meeus, example 47.a', () {
      final (lon, lat) = moonPlace(skyDays(DateTime.utc(1992, 4, 12)));
      expect(lon, closeTo(133.163, 0.05));
      expect(lat, closeTo(-3.229, 0.05));
    });

    test('Jupiter met Saturn on 21 December 2020', () {
      expect(apart(Wanderer.jupiter, Wanderer.saturn, DateTime.utc(2020, 12, 21, 18, 20)), lessThan(0.2));
    });

    test('Venus and Mercury crossed the sun', () {
      expect(apart(Wanderer.venus, Wanderer.sun, DateTime.utc(2012, 6, 6, 1, 30)), lessThan(0.27));
      expect(apart(Wanderer.mercury, Wanderer.sun, DateTime.utc(2019, 11, 11, 15, 20)), lessThan(0.27));
    });

    test('Mars stood opposite the sun in October 2020', () {
      expect(apart(Wanderer.mars, Wanderer.sun, DateTime.utc(2020, 10, 13, 23, 20)), greaterThan(176));
    });

    test('eclipses', () {
      for (final at in [DateTime.utc(2024, 4, 8, 18, 17), DateTime.utc(2017, 8, 21, 18, 26)]) {
        expect(apart(Wanderer.moon, Wanderer.sun, at), lessThan(0.6));
        expect(moonName(at), 'New moon');
      }
      final shadow = DateTime.utc(2025, 9, 7, 18, 12);
      expect(apart(Wanderer.moon, Wanderer.sun, shadow), greaterThan(179));
      expect(moonName(shadow), 'Full moon');
    });

    test('the moon grows after new moon and shrinks after full moon', () {
      expect(moonPhase(DateTime.utc(2024, 4, 12)).growing, isTrue);
      expect(moonPhase(DateTime.utc(2025, 9, 12)).growing, isFalse);
    });
  });

  group('Over a place', () {
    test('noon in Greenwich', () {
      final sun = Sky(DateTime.utc(2026, 6, 13, 12), 51.48, 0).of(Wanderer.sun);
      expect(sun.compass, closeTo(180, 0.5));
      expect(sun.height, closeTo(61.7, 0.1));
      expect(whereIs(sun), 'High in the south');
    });

    test('the pole star stands as high as the place is north, and never sets', () {
      final star = map.stars.firstWhere((s) => s.name == 'Polaris');
      final sky = Sky(DateTime.utc(2026, 12, 25, 17), 48.21, 16.37);
      expect(sky.seen(star.at).height, closeTo(48.21, 1));
      expect(sky.turns((_) => star.at), isNull);
    });

    test('the sun sets in London when the almanac says (21:21 summer time)', () {
      final sky = Sky(DateTime.utc(2026, 6, 21, 12), 51.5, -0.12);
      final sets = sky.turns((t) => placeOf(Wanderer.sun, t))!;
      // Without the bending of the air, a few minutes earlier.
      final early = DateTime.utc(2026, 6, 21, 20, 21).difference(sets).inMinutes;
      expect(early, inInclusiveRange(2, 10));
    });

    test('by day the sky of the evening is shown', () {
      final noon = DateTime.utc(2026, 12, 25, 6, 30); // 12:00 in Chennai
      final dark = Sky.nextDark(noon, chennai.lat, chennai.lon);
      expect(dark.difference(noon).inMinutes, inInclusiveRange(350, 400));
      expect(Sky.nextDark(dark, chennai.lat, chennai.lon), dark);
      expect(tonightLine(chennai, noon), isNotEmpty);
    });

    test('compass names', () {
      expect([0.0, 22.0, 23.0, 90.0, 180.0, 270.0, 359.0].map(compassName), [
        'north', 'north', 'north-east', 'east', 'south', 'west', 'north', //
      ]);
    });
  });

  group('Star list', () {
    test('is complete and sorted', () {
      expect(map.stars.length, 5044);
      expect(map.houses.length, 88);
      expect(map.stars.first.name, 'Sirius');
      for (var i = 1; i < map.stars.length; i++) {
        expect(map.stars[i].mag, greaterThanOrEqualTo(map.stars[i - 1].mag));
      }
      for (final s in map.stars.where((s) => s.house.isNotEmpty)) {
        expect(map.house(s.house), isNotNull, reason: s.house);
      }
    });

    test('Orion is made of its stars', () {
      final orion = map.house('Ori')!;
      final rigel = map.stars.firstWhere((s) => s.name == 'Rigel');
      expect(orion.lines.expand((l) => l).any((v) => v.awayFrom(rigel.at) < 0.1), isTrue);
    });
  });

  group('Cities', () {
    test('are found and guessed', () {
      expect(findCities('che').first.name, 'Chennai');
      expect(findCities('japan').map((c) => c.name), contains('Tokyo'));
      expect(findCities('zzz'), isEmpty);
      expect(findCities(' ').length, cities.length);
      expect(cities.map((c) => c.name).toSet().length, cities.length);
      expect(guessCity(const Duration(hours: 5, minutes: 30)).country, 'India');
    });
  });

  group('Pictures', () {
    const size = Size(390, 844);
    final now = SkyNow(map, Sky(DateTime.utc(2026, 12, 25, 17), chennai.lat, chennai.lon));

    test('what is in the middle of the view is painted there', () {
      final jupiter = now.wanderers[Wanderer.jupiter]!;
      final camera = SkyCamera()
        ..compass = jupiter.compass
        ..height = jupiter.height;
      expect((camera.lens(size)(jupiter)! - SkyCamera.middle(size)).distance, lessThan(0.01));
      expect(now.touched(SkyCamera.middle(size), camera.lens(size)), Wanderer.jupiter);
      // More to the south (right of east) is further right, higher up is higher on the screen.
      camera
        ..compass = 90
        ..height = 40;
      final place = camera.lens(size);
      expect(place(const Vec(0.7, -0.3, 0.64).unit)!.dx, greaterThan(size.width / 2));
      expect(place(const Vec(0.5, 0, 0.9).unit)!.dy, lessThan(SkyCamera.middle(size).dy));
    });

    test('the chart has north on top and east on the left', () {
      const chart = ChartFrame(Offset(200, 200), 100);
      expect(chart.place(const Vec(0, 1, 0))!.dy, closeTo(100, 0.01));
      expect(chart.place(const Vec(1, 0, 0))!.dx, closeTo(100, 0.01));
      expect((chart.place(const Vec(0, 0, 1))! - const Offset(200, 200)).distance, lessThan(0.01));
      expect(chart.place(const Vec(0, 0.8, -0.6)), isNull);
    });

    test('both looks paint in every direction', () {
      final words = SkyWords();
      final around = Surroundings.paint();
      final repaint = ValueNotifier<int>(0);
      for (final chosen in [null, Wanderer.moon, map.stars.first, map.house('Ori')]) {
        for (final (compass, height, zoom) in const [(0.0, 24.0, 0.75), (90.0, 40.0, 1.0), (200.0, 88.0, 2.4)]) {
          final camera = SkyCamera()
            ..compass = compass
            ..height = height
            ..zoom = zoom;
          for (final CustomPainter p in [
            VillageSkyPainter(now: now, camera: camera, around: around, words: words, chosen: chosen, time: () => 1, top: 92, repaint: repaint),
            StarChartPainter(now: now, frame: ChartFrame.fit(size, 120, 640), words: words, chosen: chosen),
          ]) {
            final recorder = ui.PictureRecorder();
            p.paint(Canvas(recorder), size);
            recorder.endRecording().dispose();
          }
        }
      }
      around.dispose();
      words.dispose();
      repaint.dispose();
    });
  });
}
