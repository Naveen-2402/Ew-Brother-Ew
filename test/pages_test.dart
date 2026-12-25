import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:ew_brother_ew/domain/days.dart';
import 'package:ew_brother_ew/domain/last_time.dart';
import 'package:ew_brother_ew/domain/letters.dart';
import 'package:ew_brother_ew/domain/models.dart' show AlertLook, AppSettings, HomeLook, LastLook, LettersLook, SkyTime;
import 'package:ew_brother_ew/ui/features/last/last_door.dart';
import 'package:ew_brother_ew/ui/features/last/last_scene.dart';
import 'package:ew_brother_ew/ui/features/letters/letter_art.dart';
import 'package:ew_brother_ew/ui/features/letters/letters_door.dart';
import 'package:ew_brother_ew/ui/features/letters/post_scene.dart';
import 'package:ew_brother_ew/ui/features/letters/sea_scene.dart';
import 'package:ew_brother_ew/ui/features/today/alert_looks.dart';
import 'package:ew_brother_ew/ui/features/today/below_lake.dart';
import 'package:ew_brother_ew/ui/features/today/below_lights.dart';
import 'package:ew_brother_ew/ui/features/today/below_wood.dart';
import 'package:ew_brother_ew/ui/features/today/sky_scene.dart' show SkyLight;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The pages Last time and Letters, and the pictures of Today's lower half.
void main() {
  const today = '2026-12-25';

  group('Days', () {
    test('are said the way people say them', () {
      expect(
        [for (final n in const [1, 12, 21, 38, 75, 186, 330, 365, 400, 740]) spanText(n)],
        ['1 day', '12 days', '3 weeks', '5 weeks', '2 months', '6 months', '11 months', '1 year', '13 months', '2 years'],
      );
      expect([ago(0), ago(1), ago(5)], ['today', 'yesterday', '5 days ago']);
      expect([ahead(0), ahead(1), ahead(90)], ['today', 'tomorrow', 'in 3 months']);
    });

    test('a month after the 31st is the last day of a shorter month', () {
      expect(const Every(1, Span.months).after('2026-01-31'), '2026-02-28');
      expect(const Every(3, Span.months).after('2026-11-30'), '2027-02-28');
      expect(const Every(1, Span.years).after('2028-02-29'), '2029-02-28');
      expect(const Every(2, Span.weeks).after(today), '2027-01-08');
      expect(const Every(45, Span.days).after(today), '2027-02-08');
    });

    test('"every" is stored and read back', () {
      for (final e in const [Every(1, Span.months), Every(45, Span.days)]) {
        expect(Every.read(e.text), e);
      }
      expect(const Every(1, Span.months).label, 'month');
      expect(const Every(3, Span.months).label, '3 months');
      expect([Every.read(null), Every.read(''), Every.read('0 days'), Every.read('3 moons')], everyElement(isNull));
    });
  });

  group('Last time', () {
    LastThing thing({List<String> days = const [], Every? every, String? expires, String since = today, String name = 'It'}) =>
        LastThing(id: 1, name: name, since: since, days: days, every: every, expires: expires);

    test('learns the usual gap', () {
      final t = thing(days: const ['2026-06-22', '2026-01-20', '2025-08-21', '2025-03-20']);
      expect(t.usual, 153);
      expect(t.due, '2026-11-22');
      expect(t.when(today), '6 months ago');
      expect(t.rhythm, 'usually every 5 months');
      expect(t.waiting(today), isTrue);
      expect(t.fresh(today), 0);
      expect(t.waiting('2026-11-21'), isFalse);
      expect(t.fresh('2026-06-22'), 1);
      // Late: reminded within a week, once more a week later, never on a day that is over.
      expect(t.reminders(today), ['2026-12-27', '2027-01-03']);
      expect(t.reminders('2026-07-01'), ['2026-11-22', '2026-11-29']);
      expect(t.reminders('2026-11-22'), ['2026-11-29', '2026-12-06']);
    });

    test('what the user said wins over what was learned', () {
      final t = thing(days: const ['2026-12-04', '2026-11-01'], every: const Every(3, Span.months));
      expect(t.due, '2027-03-04');
      expect(t.rhythm, 'every 3 months');
      expect(t.when(today), '3 weeks ago');
    });

    test('done once: nothing to go by, so it never waits and never goes dark', () {
      final t = thing(days: const [today]);
      expect(t.due, isNull);
      expect(t.rhythm, 'once so far');
      expect(t.fresh(today), 1);
      expect(t.fresh('2030-12-25'), greaterThan(0.3));
      expect(t.waiting('2030-12-25'), isFalse);
      expect(t.reminders(today), isEmpty);
    });

    test('things that run out', () {
      final t = thing(expires: '2027-07-27');
      expect(t.when(today), 'runs out in 7 months');
      expect(t.rhythm, 'on 27 Jul 2027');
      expect(t.fresh(today), 1);
      expect(t.waiting(today), isFalse);
      expect(t.waiting('2027-07-01'), isTrue);
      expect(t.when('2027-07-28'), 'ran out yesterday');
      expect(t.waiting('2027-07-28'), isTrue);
      expect(t.fresh('2027-07-28'), 0);
      expect(t.reminders(today), ['2027-06-27', '2027-07-20', '2027-07-27']);
      expect(t.reminders('2027-07-20'), ['2027-07-27']);
      expect(t.reminders('2027-07-27'), isEmpty);
      // Milk waits only at the end of its short life.
      final milk = thing(expires: '2027-01-02');
      expect(milk.waiting(today), isFalse);
      expect(milk.waiting('2026-12-31'), isTrue);
      // Put in after it had run out already.
      expect(thing(expires: '2026-12-20').waiting(today), isTrue);
    });

    test('what waits comes first, what nobody can know comes last', () {
      final list = inOrder([
        thing(name: 'once', days: const ['2026-12-01']),
        thing(name: 'later', days: const ['2026-12-01'], every: const Every(1, Span.years)),
        thing(name: 'soon', days: const ['2026-12-01'], every: const Every(1, Span.months)),
        thing(name: 'late', days: const ['2026-10-01'], every: const Every(1, Span.months)),
      ], today);
      expect([for (final t in list) t.name], ['late', 'soon', 'later', 'once']);
    });
  });

  group('Letters', () {
    Letter letter(String opens, {int id = 1, bool surprise = false, String? opened, bool? right}) =>
        Letter(id: id, text: 'Hello', written: '2026-01-01', opens: opens, surprise: surprise, opened: opened, right: right);

    test('stay closed until their day', () {
      expect(letter('2026-12-26').isAway(today), isTrue);
      expect(letter('2026-12-26').isBack(today), isFalse);
      expect(letter(today).isBack(today), isTrue);
      final read = letter('2026-12-01', opened: '2026-12-02');
      expect(read.isBack(today) || read.isAway(today), isFalse);
    });

    test('say when they come back, but never a surprise', () {
      expect(letter('2027-01-06').when(today), 'in 12 days');
      expect(letter('2031-12-25').when(today), '25 Dec 2031');
      expect(letter('2027-01-06', surprise: true).when(today), 'a surprise day');
      expect(letter('2027-01-06', surprise: true).far(today), letter('2027-11-06', surprise: true).far(today));
      expect(letter('2027-01-06').far(today), lessThan(letter('2027-12-25').far(today)));
      expect(letter('2099-01-01').far(today), 1);
    });

    test('a surprise comes within a year, never in the first month', () {
      final random = math.Random(4);
      for (var i = 0; i < 300; i++) {
        final day = surpriseDay(today, random);
        expect(day.compareTo('2027-01-24'), greaterThanOrEqualTo(0));
        expect(day.compareTo('2027-12-25'), lessThanOrEqualTo(0));
      }
    });

    test('counts how often the user was right', () {
      expect(tally([letter(today)]), isNull);
      expect(tally([letter(today, right: true)]), 'You were right 1 of 1 time so far.');
      expect(tally([letter(today, right: true), letter(today, right: false), letter(today)]), 'You were right 1 of 2 times so far.');
    });

    test('a pigeonhole for each of the next twelve months', () {
      final holes = pigeonholes([
        letter('2026-12-31', id: 1),
        letter('2027-01-06', id: 2),
        letter('2027-11-30', id: 3),
        letter('2027-12-01', id: 4),
        letter('2027-02-01', id: 5, surprise: true),
      ], today);
      expect([for (final h in holes) h.length], [1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1]);
    });

    test('bottles lie apart, on the water, the later the further out', () {
      for (final far in const [
        [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
        [1.0, 1.0, 1.0, 1.0, 1.0, 1.0],
        [0.1, 0.12, 0.5, 0.51, 0.9, 1.0],
        [0.4],
      ]) {
        final out = spread(far);
        expect(out.first, greaterThanOrEqualTo(0));
        expect(out.last, lessThanOrEqualTo(1));
        for (var i = 1; i < out.length; i++) {
          expect(out[i] - out[i - 1], greaterThan(0.169), reason: '$far');
        }
      }
      for (final size in const [Size(320, 620), Size(390, 844), Size(800, 1280)]) {
        final sea = SeaLayout(size, const EdgeInsets.only(top: 32, bottom: 24));
        expect(sea.shore - sea.horizon, greaterThan(180), reason: '$size');
        for (final far in const [0.0, 0.5, 1.0]) {
          final at = sea.spot(far, 1).at;
          expect(at.dy, inExclusiveRange(sea.horizon, sea.shore - 40), reason: '$size');
          expect(at.dx + 74, lessThan(size.width + 1), reason: '$size');
        }
      }
    });
  });

  test('the lower half of Today is the lake until another look is picked', () {
    expect(const AppSettings({}).homeLook, HomeLook.lake);
    expect(const AppSettings({'home_look': 'wood'}).homeLook, HomeLook.wood);
    expect(const AppSettings({'home_look': 'gone'}).homeLook, HomeLook.lake);
  });

  test('the sky follows the clock until it is kept at day or night', () {
    expect(const AppSettings({}).skyTime, SkyTime.clock);
    expect(const AppSettings({'sky_time': 'night'}).skyTime, SkyTime.night);
    addTearDown(() => SkyLight.held = null);
    SkyLight.held = SkyTime.day.hour;
    expect(SkyLight.now().day, 1);
    expect(SkyLight.now().glow, lessThan(0.01));
    SkyLight.held = SkyTime.night.hour;
    expect(SkyLight.now(storm: 0.5), SkyLight(22, storm: 0.5));
    expect(SkyLight.now().day, 0);
  });

  test('the pictures of an alert keep their numbers', () {
    // Stored in the database and read by Kotlin AlertLook in this order.
    expect(
      [for (final l in AlertLook.values) l.name],
      ['lighthouse', 'rooster', 'owl', 'lanterns'],
    );
  });

  test('a lantern hangs from its rope and stays inside its picture', () {
    for (final w in const [320.0, 390.0, 800.0]) {
      for (var i = 0; i < 24; i++) {
        final rope = ropeAt(w * (i + 0.5) / 24, w);
        expect(rope, inInclusiveRange(4, 24));
        final middle = LanternPainter.middle(rope, i);
        expect(middle - 33, greaterThan(rope), reason: '$w $i');
        expect(middle + 44, lessThanOrEqualTo(LanternPainter.tall), reason: '$w $i');
      }
    }
  });

  test('every picture paints', () {
    final still = ValueNotifier<int>(0);
    const sizes = [Size(103, 136), Size(180, thingTall), Size(390, 250), Size(390, 844)];
    final sea = SeaLayout(const Size(390, 844), const EdgeInsets.only(top: 32, bottom: 24));
    for (final size in sizes) {
      for (final CustomPainter p in [
        for (final look in LastLook.values) ...[
          LastBackPainter(look),
          LastDoorPainter(look),
          RowPainter(look: look, row: 1),
          for (final fresh in const [0.0, 0.04, 0.5, 1.0])
            for (final turn in const [0.4, 1.0])
              ThingPainter(look: look, fresh: () => fresh, waiting: fresh == 0, seed: 3, time: () => 5, turn: () => turn, alone: true),
        ],
        for (final look in LettersLook.values) LettersDoorPainter(look),
        for (final look in AlertLook.values) AlertLookPainter(look),
        const LetterNightPainter(),
        const PostWallPainter(counter: 60),
        SeaPainter(sea: sea, time: () => 3),
        WaterPainter(shader: null, time: () => 3, foot: 86, repaint: still),
        LakeLifePainter(time: () => 3, foot: 86, repaint: still),
        const LakeFloorPainter(),
        const WoodPainter(page: Color(0xFF1C1524), foot: 86),
        FirefliesPainter(time: () => 3, foot: 86, repaint: still),
        const PostPainter(),
        const SignPainter(wood: Color(0xFF7E5A44), seed: 3),
        const RopePainter(),
        LightsPainter(shader: null, time: () => 3, foot: 86, repaint: still),
        const ShorePainter(),
        for (final v in const [0.0, 0.25, 0.6, 1.0]) ...[
          BubblePainter(pop: v, gold: v > 0.5),
          JellyPainter(color: jellyColors.first, lit: v, seed: 2, time: () => 3),
          LanternPainter(color: lanternColors.first, lit: v, rope: 12, seed: 2),
          GlassPainter(color: glassColors.first, lit: v),
          BellPainter(awake: v, time: () => 3),
          OwlPainter(awake: v, time: () => 3),
        ],
      ]) {
        final recorder = ui.PictureRecorder();
        p.paint(Canvas(recorder), size);
        recorder.endRecording().dispose();
      }
    }
  });
}
