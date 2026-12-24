import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:ew_brother_ew/domain/cities.dart';
import 'package:ew_brother_ew/domain/sky.dart';
import 'package:ew_brother_ew/domain/sky_stories.dart';
import 'package:ew_brother_ew/domain/tonight.dart';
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

  group('One thing a night', () {
    NightThing over(DateTime now) => nightThing(now, chennai.lat, chennai.lon);

    test('rare nights', () {
      final red = over(DateTime.utc(2025, 9, 7, 12));
      expect(red.title, 'The Moon turns red');
      expect(red.at.difference(DateTime.utc(2025, 9, 7, 18, 12)).inMinutes.abs(), lessThan(15));
      expect(over(DateTime.utc(2025, 9, 7, 21, 30)).title, isNot('The Moon turns red'));
      final meeting = over(DateTime.utc(2020, 12, 21, 8));
      expect(meeting.title, 'Jupiter beside Saturn');
      expect(meeting.line, contains('one finger'));
      expect(over(DateTime.utc(2026, 12, 13, 8)).line, contains('Geminids'));
      expect(over(DateTime.utc(2027, 1, 22, 8)).title, 'The full Moon');
    });

    test('there is always something, up at that moment, with a story', () {
      final titles = <String>{};
      for (final (lat, lon) in const [(13.1, 80.3), (51.5, -0.1), (69.6, 18.9), (-33.9, 151.2)]) {
        for (var i = 0; i < 365; i += 13) {
          final now = DateTime.utc(2027, 1, 1, i % 24).add(Duration(days: i));
          final it = nightThing(now, lat, lon);
          titles.add(it.title);
          expect(it.line, isNotEmpty, reason: '${it.title} $now $lat');
          expect(it.at.isBefore(now), isFalse, reason: '${it.title} $now $lat');
          expect(it.at.difference(now).inHours, lessThan(40));
          final target = it.target;
          expect(target is Wanderer ? target : skyThing(map, target as String), isNotNull, reason: it.title);
        }
      }
      expect(titles.length, greaterThan(12));
    });

    test('the dark hours of a night', () {
      final day = Sky.nightOf(DateTime.utc(2026, 12, 25, 17), chennai.lon);
      expect((day.year, day.month, day.day), (2026, 12, 25));
      // Half past four in the morning still belongs to the evening before.
      expect(Sky.nightOf(DateTime.utc(2026, 12, 25, 23), chennai.lon).day, 25);
      final (:from, :to) = Sky.night(day, chennai.lat, chennai.lon);
      expect(from.difference(DateTime.utc(2026, 12, 25, 12, 40)).inMinutes.abs(), lessThan(20));
      expect(to.difference(from).inHours, inInclusiveRange(11, 12));
      // The midnight sun.
      final bright = Sky.night(DateTime(2027, 6, 21), 69.6, 18.9);
      expect(bright.to.difference(bright.from).inHours, 6);
    });

    test('stories fit the card, and every figure has one', () {
      for (final h in map.houses) {
        expect(storyOf(h.id), isNotEmpty, reason: h.name);
        expect(storyOf(h.id).length, lessThan(190), reason: h.name);
      }
      for (final w in Wanderer.night) {
        expect(storyOf(w), isNotEmpty);
      }
      for (final s in map.stars.take(20)) {
        expect(storyOf(s.name), isNotEmpty, reason: s.name);
      }
    });

    test('what was seen is kept', () {
      const seen = {'jupiter': '2026-12-25', 'Ori': '2026-12-26', 'Alpha Centauri': '2027-01-02'};
      expect(readSeen(writeSeen(seen)), seen);
      expect(readSeen(''), isEmpty);
      expect(readSeen('rubbish;=2026-12-25;Ori=x'), isEmpty);
      expect(skyThing(map, 'jupiter'), Wanderer.jupiter);
      expect(skyKey(skyThing(map, 'Ori')!), 'Ori');
      expect((skyThing(map, 'Alpha Centauri')! as Star).name, 'Alpha Centauri');
      expect(skyThing(map, ''), isNull);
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

    test("the phone's own place comes before the picked city", () {
      expect(skyPlace('', ''), isNull);
      expect(skyPlace('', 'Tokyo')!.name, 'Tokyo');
      final here = skyPlace(placeText(13.0621, 80.2312), 'Tokyo')!;
      expect(here.name, 'Chennai');
      expect(here.lat, 13.1);
      expect(skyPlace('12.0,79.0', '')!.name, startsWith('Near '));
      expect(skyPlace('-30.0,-20.0', '')!.name, 'Your place');
      expect(skyPlace('rubbish', 'Tokyo')!.name, 'Tokyo');
      expect(skyPlace('99.0,10.0', ''), isNull);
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

    test('pointing the phone: what it looks at is in the ring, the top of the screen is up', () {
      Vec at(double compass, double height) {
        final flat = Offset.fromDirection((90 - compass) * math.pi / 180, math.cos(height * math.pi / 180));
        return Vec(flat.dx, flat.dy, math.sin(height * math.pi / 180));
      }

      for (final (compass, height, lean) in const [(100.0, 45.0, 0.3), (250.0, 30.0, -0.8), (10.0, 89.9, 1.2), (359.0, 60.0, 0.0)]) {
        final ahead = at(compass, height);
        final right = at(compass + 90, 0);
        final up = at(compass, height + 90);
        final c = math.cos(lean);
        final s = math.sin(lean);
        final over = Vec(up.x * c + right.x * s, up.y * c + right.y * s, up.z * c + right.z * s);
        final camera = SkyCamera()..hold(ahead, over, 0);
        final place = camera.lens(size);
        final mid = SkyCamera.middle(size);
        expect((place(ahead)! - mid).distance, lessThan(0.5), reason: '$compass $height');
        final above = place(Vec(ahead.x + over.x * 0.1, ahead.y + over.y * 0.1, ahead.z + over.z * 0.1).unit)!;
        expect(above.dx, closeTo(mid.dx, 0.5), reason: '$compass $height');
        expect(above.dy, lessThan(mid.dy - 20), reason: '$compass $height');
        final (ahead2, over2) = camera.stance;
        expect(ahead2.awayFrom(ahead), lessThan(0.01));
        expect(over2.awayFrom(over), lessThan(0.01));
        expect(camera.wayTo(right), closeTo(-lean, 0.01));
      }
    });

    test('in the lap or on a table the picture stays level and shows the way ahead', () {
      final lap = SkyCamera()..hold(const Vec(0.707, 0, -0.707), const Vec(0.707, 0, 0.707), 2);
      expect(lap.compass, closeTo(92, 0.1));
      expect(lap.height, SkyCamera.lowest);
      expect(lap.roll, closeTo(0, 0.001));
      final table = SkyCamera()..hold(const Vec(0, 0, -1), const Vec(1, 0, 0), 0);
      expect(table.compass, closeTo(90, 0.1));
      expect(table.roll, 0);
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
      for (final (chosen, roll) in [(null, 0.0), (Wanderer.moon, 0.7), (map.stars.first, -2.0), (map.house('Ori'), 0.0)]) {
        for (final (compass, height, zoom) in const [(0.0, 24.0, 0.75), (90.0, 40.0, 1.0), (200.0, 88.0, 2.4)]) {
          final camera = SkyCamera()
            ..compass = compass
            ..height = height
            ..zoom = zoom
            ..roll = roll
            ..held = roll != 0;
          for (final CustomPainter p in [
            VillageSkyPainter(now: now, camera: camera, around: around, words: words, chosen: chosen, seen: const {'Ori': '2026-12-25', 'Sirius': '2026-12-25'}, time: () => 1, top: 92, repaint: repaint),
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
