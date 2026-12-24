import 'dart:math' as math;

import 'package:ew_brother_ew/domain/puzzles/ice_slide.dart';
import 'package:ew_brother_ew/domain/puzzles/jugs.dart';
import 'package:ew_brother_ew/ui/features/play/ice_scene.dart';
import 'package:ew_brother_ew/ui/features/play/jugs_scene.dart';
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
}
