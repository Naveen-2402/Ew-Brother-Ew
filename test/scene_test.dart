import 'dart:math' as math;

import 'package:ew_brother_ew/data/repositories.dart';
import 'package:ew_brother_ew/domain/games.dart';
import 'package:ew_brother_ew/domain/models.dart';
import 'package:ew_brother_ew/domain/puzzles/ice_slide.dart';
import 'package:ew_brother_ew/domain/puzzles/jugs.dart';
import 'package:ew_brother_ew/domain/puzzles/towers.dart';
import 'package:ew_brother_ew/domain/puzzles/twin_walkers.dart';
import 'package:ew_brother_ew/ui/features/habits/garden_scene.dart';
import 'package:ew_brother_ew/ui/features/play/clock_scene.dart';
import 'package:ew_brother_ew/ui/features/play/forge_scene.dart';
import 'package:ew_brother_ew/ui/features/play/ice_scene.dart';
import 'package:ew_brother_ew/ui/features/play/jugs_scene.dart';
import 'package:ew_brother_ew/ui/features/play/star_scene.dart';
import 'package:ew_brother_ew/ui/features/play/town_scene.dart';
import 'package:ew_brother_ew/ui/features/play/twin_scene.dart';
import 'package:ew_brother_ew/ui/features/play/village_scene.dart';
import 'package:ew_brother_ew/ui/features/review/review_screen.dart';
import 'package:ew_brother_ew/ui/features/stats/mountain_scene.dart';
import 'package:ew_brother_ew/ui/features/tasks/task_scene.dart';
import 'package:ew_brother_ew/ui/features/today/sky_scene.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The drawn games: the picture must end where the rules say.
void main() {
  const padding = EdgeInsets.only(top: 90, bottom: 24);

  double contrast(Color a, Color b) {
    final x = a.computeLuminance() + 0.05;
    final y = b.computeLuminance() + 0.05;
    return x > y ? x / y : y / x;
  }

  group('Jugs scene', () {
    test('a leaning jug pours exactly when its liquid reaches the lip', () {
      final l = JugsLayout(size: const Size(390, 844), padding: padding, caps: const [8, 5, 3], share: false);
      for (final tall in l.heights) {
        for (var k = 1; k <= 19; k++) {
          final h = tall * 0.05 * k;
          final slope = math.tan(l.lean(h, tall));
          expect(l.middle(h, slope) + slope * l.half, closeTo(tall, 0.01), reason: 'level $h of $tall');
        }
      }
    });

    test('jugs fit between the text and the counter, side by side', () {
      for (final size in const [Size(320, 580), Size(360, 640), Size(390, 844), Size(480, 1000), Size(800, 1280), Size(1290, 580)]) {
        for (final caps in const [
          [15, 2],
          [17, 9, 2],
        ]) {
          final l = JugsLayout(size: size, padding: padding, caps: caps, share: false);
          expect(l.seat - l.heights.reduce(math.max), greaterThan(padding.top), reason: '$size');
          expect(l.pitch, greaterThan(l.half * 2), reason: '$size');
          expect(l.xs.first - l.pitch / 2, greaterThanOrEqualTo(0), reason: '$size');
          expect(l.xs.last + l.pitch / 2, lessThanOrEqualTo(size.width), reason: '$size');
          expect(size.height - padding.bottom - l.front, greaterThanOrEqualTo(165), reason: '$size: room for the buttons');
        }
      }
    });

    test('playing the solution ends on the solved amounts', () {
      for (final n in const [1, 12, 20, 40]) {
        final lv = JugsGenerator.generate(n);
        final stage = JugsStage(lv.caps, lv.start);
        var state = List.of(lv.start);
        var landed = 0;
        for (final a in lv.solution) {
          final next = lv.apply(state, a)!;
          stage.play(a, state, next, onDone: lv.solved(next) ? () => landed++ : null);
          state = next;
          for (var i = 0; i < 400 && stage.step(1 / 60); i++) {}
          for (var i = 0; i < lv.caps.length; i++) {
            expect(stage.shown[i], closeTo(state[i], 0.01), reason: 'level $n, $a');
          }
        }
        expect(landed, 1, reason: 'level $n');
      }
    });
  });

  group('Ice scene', () {
    test('playing the solution stops on every cell the rules say, and breaks the cracks', () {
      for (final n in const [1, 20, 36, 50, 65, 80]) {
        final lv = IceGenerator.generate(n);
        final stage = IceStage(lv.board, lv.start);
        var at = lv.start;
        var broken = 0;
        for (final d in lv.solution) {
          final end = lv.board.slide(at, d, broken);
          var done = 0;
          stage.slide(at, end, d, broken, onDone: () => done++);
          at = end.cell;
          broken = end.broken;
          for (var i = 0; i < 600 && stage.step(1 / 60); i++) {}
          expect(done, 1, reason: 'level $n');
          expect(stage.at.dx.round(), at % lv.width, reason: 'level $n');
          expect(stage.at.dy.round(), at ~/ lv.width, reason: 'level $n');
          for (var i = 0; i < lv.board.cracks.length; i++) {
            expect(stage.open[i], (broken & (1 << i)) != 0 ? 1 : 0, reason: 'level $n crack $i');
          }
        }
        expect(at, lv.goal);
      }
    });

    test('the board fits between the text and the buttons', () {
      for (final size in const [Size(320, 580), Size(360, 640), Size(390, 844), Size(800, 1280), Size(1290, 580)]) {
        final l = IceLayout(size: size, padding: padding, columns: 9, rows: 12);
        expect(l.cell, greaterThanOrEqualTo(18), reason: '$size');
        expect(l.board.top, greaterThanOrEqualTo(padding.top + 80), reason: '$size');
        expect(l.board.bottom, lessThanOrEqualTo(size.height - padding.bottom - 120), reason: '$size');
        expect(l.board.left, greaterThanOrEqualTo(8), reason: '$size');
      }
    });
  });

  const screens = [Size(320, 580), Size(360, 640), Size(390, 844), Size(480, 1000), Size(800, 1280), Size(1290, 660)];

  group('Twin scene', () {
    test('playing the solution ends on every cell the rules say, even when swiped fast', () {
      for (final n in const [1, 21, 40, 70, 90]) {
        final lv = TwinGenerator.generate(n);
        for (final frames in const [600, 3]) {
          final stage = TwinStage(lv.boards, lv.topStart, lv.bottomStart);
          var top = lv.topStart;
          var bottom = lv.bottomStart;
          var landed = 0;
          for (final d in lv.solution) {
            final m = lv.boards.move(top, bottom, d);
            top = m.top;
            bottom = m.bottom;
            stage.play(top, bottom, d, onDone: lv.boards.solved(top, bottom) ? () => landed++ : null);
            for (var i = 0; i < frames && stage.step(1 / 60); i++) {}
          }
          for (var i = 0; i < 600 && stage.step(1 / 60); i++) {}
          expect((stage.fire.at - TwinStage.spot(lv.boards, top)).distance, lessThan(0.001), reason: 'level $n');
          expect((stage.moon.at - TwinStage.spot(lv.boards, bottom)).distance, lessThan(0.001), reason: 'level $n');
          expect(landed, 1, reason: 'level $n');
        }
      }
    });

    test('both boards fit between the text and the buttons', () {
      for (final size in const [Size(350, 640), Size(360, 640), Size(390, 844), Size(480, 1000), Size(800, 1280), Size(1290, 640)]) {
        final l = TwinLayout(size: size, padding: padding, columns: 6, rows: 6);
        expect(l.cell, greaterThanOrEqualTo(20), reason: '$size');
        expect(l.upper.top, greaterThanOrEqualTo(padding.top + 80), reason: '$size');
        expect(l.lower.bottom, lessThanOrEqualTo(size.height - padding.bottom - 125), reason: '$size');
      }
    });
  });

  group('Forge scene', () {
    test('every blow lands once, also when the next one starts early', () {
      final stage = ForgeStage()..set([for (var i = 0; i < 4; i++) (id: i, slot: i, value: i + 1)]);
      final hits = <int>[];
      stage.fuse(0, 1, id: 10, value: 3, onHit: () => hits.add(10));
      stage.step(1 / 60);
      stage.fuse(10, 2, id: 11, value: 6, onHit: () => hits.add(11)); // before the first has landed
      expect(hits, [10]);
      for (var i = 0; i < 600 && stage.step(1 / 60); i++) {}
      expect(hits, [10, 11]);
      // Undo while a blow is in the air: it never lands.
      stage.fuse(11, 3, id: 12, value: 10, onHit: () => hits.add(12));
      stage.set([(id: 11, slot: 2, value: 6), (id: 3, slot: 3, value: 4)]);
      for (var i = 0; i < 600 && stage.step(1 / 60); i++) {}
      expect(hits, [10, 11]);
    });

    test('ingots are big enough to tap and stay inside the hearth', () {
      for (final size in const [Size(330, 660), Size(390, 844), Size(480, 1000), Size(800, 1280), Size(1290, 660)]) {
        for (final count in const [4, 5]) {
          final l = ForgeLayout(size: size, padding: padding, count: count);
          expect(l.half * 2.24, greaterThanOrEqualTo(44), reason: '$size');
          for (final s in l.slots) {
            expect(l.hearth.contains(s - Offset(l.half, l.half)), isTrue, reason: '$size');
            expect(l.hearth.contains(s + Offset(l.half, l.half)), isTrue, reason: '$size');
          }
          expect(l.racks.last, lessThan(l.hearth.bottom - 20), reason: '$size');
        }
      }
    });
  });

  group('Town scene', () {
    test('buildings end as the grid says and all windows come on', () {
      final p = TowersGenerator.generate(12);
      final stage = TownStage(p.n)..set(p.givens, atOnce: true);
      for (var i = 0; i < 600 && stage.step(1 / 60); i++) {}
      stage
        ..set(p.solution)
        ..celebrate();
      var frames = 0;
      while (stage.step(1 / 60)) {
        frames++;
        expect(frames, lessThan(900));
      }
      expect(stage.won, greaterThan(2)); // the win card waits for that
    });

    test('lots and signs fit between the text and the keys', () {
      for (final size in screens) {
        final l = TownLayout(size: size, padding: padding, n: 6);
        expect(l.cell, greaterThanOrEqualTo(24), reason: '$size');
        for (var i = 0; i < 24; i++) {
          final sign = Rect.fromCircle(center: l.sign(i), radius: l.cell * 0.28);
          expect(sign.left, greaterThanOrEqualTo(0), reason: '$size');
          expect(sign.right, lessThanOrEqualTo(size.width), reason: '$size');
          expect(sign.top, greaterThanOrEqualTo(padding.top + 80), reason: '$size');
          expect(sign.bottom, lessThanOrEqualTo(size.height - padding.bottom - 125), reason: '$size');
        }
      }
    });
  });

  const tall = [Size(350, 640), Size(360, 640), Size(390, 844), Size(480, 1000), Size(800, 1280), Size(1290, 640)];

  group('Clock scene', () {
    test('the gears end one tooth further per right answer', () {
      final stage = ClockStage();
      for (var n = 0; n < 5; n++) {
        stage
          ..answer(true)
          ..step(1 / 60); // answered fast
      }
      for (var i = 0; i < 600 && stage.step(1 / 60); i++) {}
      expect(stage.turn, 5);
      stage.finish(passed: true);
      var frames = 0;
      while (stage.step(1 / 60)) {
        expect(++frames, lessThan(400)); // the fireworks stop
      }
      stage.reset();
      expect(stage.end, isNull);
    });

    test('fuse, dial and keys fit under each other', () {
      for (final size in tall) {
        final l = ClockLayout(size: size, padding: padding);
        expect(l.keyHeight, greaterThanOrEqualTo(46), reason: '$size');
        expect(l.radius, greaterThanOrEqualTo(80), reason: '$size');
        expect(l.dial.dy - l.radius * 1.12, greaterThanOrEqualTo(l.fuseTop + 40), reason: '$size');
        expect(l.dial.dy + l.radius * 1.12, lessThanOrEqualTo(l.bench), reason: '$size');
        expect(l.fuse.length, greaterThan(size.width * 0.7), reason: '$size');
        expect(l.keys + 4 * l.keyHeight + 3 * ClockLayout.keyGap, closeTo(size.height - padding.bottom - 12, 0.01), reason: '$size');
      }
    });
  });

  group('Star scene', () {
    test('stars and their numbers stay in the sky, left to right', () {
      for (final size in tall) {
        for (var seed = 1; seed < 60; seed++) {
          final l = SkyLayout(size: size, padding: padding, seed: seed);
          expect(l.floor, lessThan(l.controls), reason: '$size');
          for (var i = 0; i < 6; i++) {
            final number = l.stars[i].dy + (l.up(i) ? -31 : 31) * l.unit;
            expect(number - 14 * l.unit, greaterThanOrEqualTo(l.moons + 10), reason: '$size $seed');
            expect(number + 14 * l.unit, lessThanOrEqualTo(l.floor - 48), reason: '$size $seed');
            if (i > 0) expect(l.stars[i].dx - l.stars[i - 1].dx, greaterThan(30), reason: '$size $seed');
          }
        }
      }
    });

    test('everything comes to rest', () {
      final stage = SkyStage()..show();
      for (var i = 0; i < 200 && stage.step(1 / 60); i++) {}
      expect(stage.step(1 / 60), isFalse);
      for (var i = 0; i < 6; i++) {
        expect(stage.out(i), 1);
      }
      stage.answer(right: true);
      expect(stage.step(1 / 60), isTrue);
      stage.finish(passed: true);
      for (var i = 0; i < 600 && stage.step(1 / 60); i++) {}
      expect(stage.step(1 / 60), isFalse);
      expect(SeriesLevels.rounds, 5); // one moon each
    });
  });

  group('Village', () {
    test('the first star lights something, and it only gets brighter', () {
      expect(villageLight(0, 90), 0);
      expect(villageLight(1, 90), greaterThan(0.12));
      for (var s = 1; s < 120; s++) {
        expect(villageLight(s + 1, 90), greaterThanOrEqualTo(villageLight(s, 90)));
      }
      expect(villageLight(90, 90), 1);
      expect(villageLight(400, 90), 1);
    });

    test('the names stay on the screen and off the buildings', () {
      for (final width in const [320.0, 360.0, 412.0, 800.0]) {
        for (final text in const [1.0, 1.5]) {
          final l = VillageLayout(width: width, top: 30, text: text);
          for (var i = 0; i < villagePlaces; i++) {
            final sign = l.sign(i);
            expect(sign.left, greaterThanOrEqualTo(8), reason: '$width');
            expect(sign.right, lessThanOrEqualTo(width - 8), reason: '$width');
            expect(sign.width, greaterThan(140), reason: '$width');
            expect((l.at(i).dx - sign.center.dx).abs() - sign.width / 2, greaterThan(l.scale), reason: '$width');
            // Level with the building, and clear of the next row's words.
            expect((sign.center.dy - l.at(i).dy).abs(), lessThan(l.scale * 0.2), reason: '$width');
            if (i > 0) expect(sign.top, greaterThan(l.sign(i - 1).bottom + 40), reason: '$width');
          }
          expect(l.river, greaterThan(l.at(4).dy + l.scale), reason: '$width');
          expect(l.river, lessThan(l.sign(5).top - l.scale), reason: '$width');
        }
      }
    });
  });

  group('Today sky', () {
    test('a storm gathers only as the reels near the limit', () {
      expect(stormFor(0, 50), 0);
      expect(stormFor(25, 50), 0);
      expect(stormFor(50, 50), 1);
      expect(stormFor(400, 50), 1);
      expect(stormFor(5, 0), 1); // no limit set to divide by: no crash
      for (var n = 0; n < 60; n++) {
        expect(stormFor(n + 1, 50), greaterThanOrEqualTo(stormFor(n, 50)));
      }
    });

    test('the sun is up by day and the moon at night', () {
      const width = 390.0;
      const land = 330.0;
      for (final hour in const [8.0, 12.0, 16.0]) {
        expect(SkyLight(hour).day, greaterThan(0.9), reason: '$hour');
        expect(SkyLight(hour).sun(width, land).dy, lessThan(land), reason: '$hour');
      }
      for (final hour in const [21.0, 0.0, 3.0]) {
        expect(SkyLight(hour).day, lessThan(0.1), reason: '$hour');
        expect(SkyLight(hour).moon(width, land).dy, lessThan(land), reason: '$hour');
        expect(SkyLight(hour).sun(width, land).dy, greaterThan(land), reason: '$hour');
        expect(SkyLight(hour).lamps, greaterThan(0.8), reason: '$hour');
      }
    });
  });

  group('Habit garden', () {
    test('a plant grows with its streak', () {
      expect(plantSize(0), 0);
      for (var n = 0; n < 100; n++) {
        expect(plantSize(n + 1), greaterThan(plantSize(n)));
      }
      expect(plantSize(400), lessThanOrEqualTo(1));
    });

    test('every tick of today grows it, and a new day takes nothing away', () {
      HabitStatus at(int count, {int streak = 0}) => HabitStatus(
            habit: const Habit(
              id: 1,
              name: 'Water',
              icon: 'water',
              reminderTime: null,
              isActive: true,
              position: 0,
              target: 4,
              plant: PlantForm.pineapple,
            ),
            doneToday: count >= 4,
            streak: count >= 4 ? streak + 1 : streak,
            last7: const [false, false, false, false, false, false, false],
            count: count,
          );
      for (final streak in const [0, 13]) {
        final stage = GardenStage();
        var size = plantSize(streak) - 0.01;
        var open = -0.2;
        for (var count = 0; count <= 4; count++) {
          stage.set([at(count, streak: streak)], '2026-12-25');
          expect(stage.plants.single.watered, count == 0 ? greaterThan(1) : 0); // each tick waters it
          for (var i = 0; i < 400 && stage.step(0.05); i++) {}
          final p = stage.plants.single;
          expect(p.form, PlantForm.pineapple);
          expect(p.size, greaterThan(size), reason: '$count of 4 after $streak days');
          expect(p.open, greaterThan(open + 0.1), reason: '$count of 4 after $streak days');
          size = p.size;
          open = p.open;
        }
        expect(size, closeTo(plantSize(streak + 1), 0.01));
        // The next morning: as big, but closed again.
        stage.set([at(0, streak: streak + 1)], '2026-12-26');
        for (var i = 0; i < 400 && stage.step(0.05); i++) {}
        expect(stage.plants.single.size, closeTo(size, 0.01));
        expect(stage.plants.single.open, closeTo(0, 0.01));
      }
    });

    test('a plant and its tag fit in the strip, however narrow or tall it is', () {
      for (final width in const [320.0, 360.0, 390.0, 800.0]) {
        final spot = PlantSpot(width);
        // Glass bell and its knob above the foot, the tag below it.
        final above = (82 + 12 + 6 + 4) * spot.scale;
        for (final tall in [spot.height, spot.height + 40, spot.height * 2]) {
          final foot = spot.foot(tall);
          expect(foot.dy - above, greaterThanOrEqualTo(0), reason: '$width x $tall');
          expect(foot.dy + 24, lessThanOrEqualTo(tall), reason: '$width x $tall');
          expect(foot.dx + 26 * spot.scale, lessThan(spot.wide), reason: '$width');
        }
        // The words, seven days of them, and the tick beside it.
        expect(width - spot.wide - 4 - 8 - 62, greaterThan(150), reason: '$width');
      }
    });

    test('words on the lawn are readable at every hour', () {
      for (var hour = 0.0; hour < 24; hour += 0.25) {
        final light = SkyLight(hour);
        final words = brightLawn(light) ? dayLawn : nightLawn;
        for (final odd in const [true, false]) {
          final lawn = lawnColor(light, odd: odd);
          for (final c in [words.text, words.muted, words.good, words.warn]) {
            expect(contrast(c, lawn), greaterThan(4.5), reason: '$c at $hour');
          }
        }
      }
    });

    test('plants settle at their size, are watered on a tick, and sleep while paused', () {
      HabitStatus habit({required bool done, List<HabitPause> pauses = const []}) => HabitStatus(
            habit: Habit(
              id: 3,
              name: 'Read',
              icon: 'book',
              reminderTime: null,
              isActive: true,
              position: 0,
              pauses: pauses,
            ),
            doneToday: done,
            streak: 12,
            last7: const [true, true, true, true, true, true, false],
          );
      final stage = GardenStage()..set([habit(done: false)], '2026-12-24');
      void settle() {
        for (var i = 0; i < 400 && stage.step(0.05); i++) {}
      }

      settle();
      final p = stage.plants.single;
      expect(p.size, closeTo(plantSize(12), 0.01));
      expect(stage.step(0.05), isFalse);
      stage.set([habit(done: true)], '2026-12-24');
      expect(p.watered, 0);
      settle();
      expect(p.open, closeTo(1, 0.01));
      expect(p.sleep, 0);
      stage.set([habit(done: false, pauses: const [HabitPause(id: 1, from: '2026-12-20')])], '2026-12-24');
      settle();
      expect(p.sleep, closeTo(1, 0.01));
      stage.set([], '2026-12-24');
      expect(stage.plants, isEmpty);
    });
  });

  group('Tasks pages', () {
    test('words on the water are readable at every hour', () {
      for (var hour = 0.0; hour < 24; hour += 0.25) {
        for (var t = 0.035; t <= 1; t += 0.05) {
          final water = lakeColor(SkyLight(hour), t);
          for (final c in [sceneWords.text, sceneWords.muted, sceneWords.good, sceneWords.warn]) {
            expect(contrast(c, water), greaterThan(4.5), reason: '$c at $hour, $t down');
          }
        }
      }
    });

    test('words on every cloth are readable, down to its shaded foot', () {
      for (final mood in TaskMood.values) {
        for (var id = 0; id < 3; id++) {
          final foot = Color.alphaBlend(clothShade, clothColor(mood, id));
          for (final c in [clothWords.text, clothWords.muted, clothWords.good, clothWords.warn]) {
            expect(contrast(c, foot), greaterThan(4.5), reason: '$c on $mood $id');
          }
        }
      }
    });

    test('a ticked task leaves, and the train stops at the station', () {
      for (final look in TasksLook.values) {
        final stage = TaskStage()..sent.add(SentTask(1, TaskMood.plain, const Offset(32, 300)));
        var frames = 0;
        while (stage.step(1 / 60, look, 420)) {
          expect(++frames, lessThan(400), reason: '$look');
        }
        expect(stage.sent, isEmpty);
        expect(stage.train, look == TasksLook.train ? 420 : null);
      }
      // One task less: the train moves up a row.
      final stage = TaskStage()..train = 420;
      expect(stage.step(1 / 60, TasksLook.train, 356), isTrue);
      expect(stage.train, inExclusiveRange(356, 420));
    });
  });

  group('Mountains', () {
    test('a mountain is exactly as high as its number and hides no other top', () {
      for (final width in const [320.0, 390.0, 800.0]) {
        for (final n in const [1, 7, 10]) {
          final l = RangeLayout(width: width, count: n);
          expect(l.alone, isTrue);
          expect(l.foot, lessThan(l.slot));
          for (var i = 0; i < n; i++) {
            final box = l.mountain(i, 200, 120).getBounds();
            expect(box.top, closeTo(80, 0.01), reason: '$width, $i of $n');
            expect(box.bottom, closeTo(200, 0.01), reason: '$width, $i of $n');
            expect(l.at(l.x(i)), i);
          }
          expect(l.at(-50), 0);
          expect(l.at(width + 50), n - 1);
        }
      }
    });

    test('a long range goes through every number and never above it', () {
      for (final n in const [11, 30, 92, 53]) {
        final l = RangeLayout(width: 390, count: n);
        expect(l.alone, isFalse);
        final highs = [for (var i = 0; i < n; i++) i % 5 == 0 ? 0.0 : RangeLayout.tallest * scatter(i, 9)];
        final range = l.range(highs, 200);
        for (var i = 0; i < n; i++) {
          final top = 200 - highs[i];
          expect(range.contains(Offset(l.x(i), top - 1)), isFalse, reason: '$i of $n');
          if (highs[i] > 6) expect(range.contains(Offset(l.x(i), top + 5)), isTrue, reason: '$i of $n');
          expect(l.at(l.x(i)), i);
        }
        expect(range.getBounds().top, closeTo(200 - highs.reduce(math.max), 0.01));
      }
    });

    test('words on the water are readable at every hour', () {
      for (var hour = 0.0; hour < 24; hour += 0.25) {
        final water = waterColor(SkyLight(hour));
        final words = waterWords(water);
        for (final c in [words.text, words.muted, words.good, words.warn, words.bad, words.insta, words.shorts]) {
          expect(contrast(c, water), greaterThan(4.5), reason: '$c at $hour');
        }
      }
    });
  });

  group('Your week', () {
    List<DayRecord> days(String month, int first, {int reels = 0, int tasks = 0, int ticks = 0, int due = 0}) => [
          for (var i = 0; i < 7; i++)
            DayRecord(
              date: '$month-${(first + i).toString().padLeft(2, '0')}',
              reels: ReelDay(date: '$month-${(first + i).toString().padLeft(2, '0')}', instagram: reels, youtube: 0, seconds: 0),
              screenSeconds: 0,
              habitsDone: ticks,
              habitsTotal: due,
              tasksDone: i == 3 ? tasks + 1 : tasks,
              focusSeconds: 0,
            ),
        ];

    test('compares the week with the one before', () {
      final w = WeekReview(
        days('2026-12', 14, reels: 40, tasks: 2, ticks: 3, due: 4),
        days('2026-12', 7, reels: 50, tasks: 1, ticks: 1, due: 4),
        const [],
      );
      expect(w.reels, 280);
      expect(w.reelsChange, '20% fewer than last week');
      expect(w.moreReels, isFalse);
      expect(w.tasks, 15);
      expect(w.tasksChange, '+7 on last week');
      expect(w.ticks, 21);
      expect(w.consistency, 75);
      expect(w.good, isTrue);
      expect(w.bestDay, 'Best day: Thursday');
      expect(w.bestStreak, isNull);
    });

    test('says nothing it cannot know in a first or an empty week', () {
      final empty = [
        for (final r in days('2026-12', 7))
          DayRecord(
            date: r.date,
            reels: r.reels,
            screenSeconds: 0,
            habitsDone: 0,
            habitsTotal: 0,
            tasksDone: 0,
            focusSeconds: 0,
          ),
      ];
      final w = WeekReview(empty, empty, const []);
      expect(w.tasksChange, isNull);
      expect(w.reelsChange, isNull);
      expect(w.consistency, isNull);
      expect(w.bestDay, isNull);
      expect(w.good, isFalse);
      expect(WeekReview(days('2026-12', 14, reels: 9), empty, const []).tasksChange, 'New this week');
    });
  });
}
