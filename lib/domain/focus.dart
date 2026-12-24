import 'dart:math' as math;

/// The focus timer's rules. The timer itself runs in Kotlin (notify/FocusTimer.kt); the app reads it.

/// A running focus session or break.
class FocusRun {
  const FocusRun({required this.id, required this.isBreak, required this.start, required this.end, this.taskTitle});

  final int id;
  final bool isBreak;
  final DateTime start;
  final DateTime end;

  /// The task it's for (null: none).
  final String? taskTitle;

  Duration left(DateTime now) => end.isAfter(now) ? end.difference(now) : Duration.zero;

  /// 0 just started, 1 over.
  double progress(DateTime now) =>
      (now.difference(start).inMilliseconds / math.max(1, end.difference(start).inMilliseconds)).clamp(0.0, 1.0);
}

/// Today's finished sessions, and all minutes focused (given-up sessions too).
typedef FocusDay = ({int sessions, int minutes});

const minFocus = 5;
const maxFocus = 120;
const focusStep = 5;

/// Sessions before a long break. Same as SET in FocusTimer.kt.
const sessionsPerSet = 4;

/// The next break: [short], or three times that (30 min at most) after every 4th session of the
/// day. Same rule as breakMinutes in FocusTimer.kt.
int breakMinutes(int short, int sessionsToday) =>
    sessionsToday > 0 && sessionsToday % sessionsPerSet == 0 ? math.min(30, short * 3) : short;

/// The dial: 5 minutes at its left end (0), 120 at its right (1).
double dialOf(int minutes) => (minutes - minFocus) / (maxFocus - minFocus);

int minutesAt(double dial) {
  const steps = (maxFocus - minFocus) ~/ focusStep;
  return minFocus + (dial.clamp(0.0, 1.0) * steps).round() * focusStep;
}

/// "24:59", or "1:24:59" from an hour on. Rounded up, so it ends on 0:01 and then stops.
String formatCountdown(Duration left) {
  final s = (left.inMilliseconds / 1000).ceil();
  String two(int v) => v.toString().padLeft(2, '0');
  final h = s ~/ 3600;
  final rest = '${h > 0 ? two(s % 3600 ~/ 60) : s ~/ 60}:${two(s % 60)}';
  return h > 0 ? '$h:$rest' : rest;
}

const _doneLines = [
  'The sun is up over the library.',
  'That time is yours now. Nobody scrolls it back.',
  'Stand up, drink some water.',
  'Every lamp lit. Good work.',
];

String focusDoneLine(int id) => _doneLines[id % _doneLines.length];
