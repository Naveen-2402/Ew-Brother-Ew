import 'dart:math' as math;

import '../core/format.dart';
import 'days.dart';

/// A letter the user wrote to themselves. It stays closed until [opens].
class Letter {
  const Letter({
    required this.id,
    required this.text,
    required this.written,
    required this.opens,
    this.surprise = false,
    this.guess,
    this.sure = 70,
    this.opened,
    this.right,
  });

  final int id;
  final String text;

  /// Day keys: written on, comes back on, opened on (null: not yet).
  final String written;
  final String opens;
  final String? opened;

  /// The day was drawn by the app and is kept secret.
  final bool surprise;

  /// "Was I right?": what the user thought would happen, how sure they were (50 to 100), and the
  /// answer once it came back.
  final String? guess;
  final int sure;
  final bool? right;

  /// It came back and waits to be opened.
  bool isBack(String today) => opened == null && opens.compareTo(today) <= 0;

  /// Still on its way.
  bool isAway(String today) => opened == null && opens.compareTo(today) > 0;

  /// When it comes back: "in 12 days", "25 Dec 2031", "a surprise day".
  String when(String today) {
    if (surprise) return 'a surprise day';
    final days = daysBetween(today, opens);
    return days < 300 ? ahead(days) : formatShortDate(opens, withYear: true);
  }

  /// How far out it is, 0 (back tomorrow) to 1 (ten years and more). A surprise doesn't give
  /// itself away: it drifts anywhere in between.
  double far(String today) => surprise
      ? 0.3 + 0.45 * ((id * 37) % 10) / 10
      : (math.log(math.max(1, daysBetween(today, opens))) / math.log(3650)).clamp(0.0, 1.0);
}

/// A surprise day: a month to a year from [today].
String surpriseDay(String today, math.Random random) => daysAfter(today, 30 + random.nextInt(336));

/// "You were right 3 of 5 times.", or null before the first answer.
String? tally(Iterable<Letter> letters) {
  final asked = [for (final l in letters) if (l.right != null) l];
  if (asked.isEmpty) return null;
  final right = asked.where((l) => l.right!).length;
  return 'You were right $right of ${asked.length} ${asked.length == 1 ? 'time' : 'times'} so far.';
}
