import 'dart:math' as math;

import 'package:ew_brother_ew/domain/games.dart';
import 'package:ew_brother_ew/domain/puzzles/ice_slide.dart';
import 'package:ew_brother_ew/domain/puzzles/jugs.dart';
import 'package:ew_brother_ew/domain/puzzles/towers.dart';
import 'package:ew_brother_ew/domain/puzzles/twin_walkers.dart';
import 'package:ew_brother_ew/ui/features/play/clock_scene.dart';
import 'package:ew_brother_ew/ui/features/play/forge_scene.dart';
import 'package:ew_brother_ew/ui/features/play/ice_scene.dart';
import 'package:ew_brother_ew/ui/features/play/jugs_scene.dart';
import 'package:ew_brother_ew/ui/features/play/star_scene.dart';
import 'package:ew_brother_ew/ui/features/play/town_scene.dart';
import 'package:ew_brother_ew/ui/features/play/twin_scene.dart';
import 'package:ew_brother_ew/ui/features/play/village_scene.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The drawn games: the picture must end where the rules say.
void main() {
  const padding = EdgeInsets.only(top: 90, bottom: 24);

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
          }
        }
      }
    });
  });
}
