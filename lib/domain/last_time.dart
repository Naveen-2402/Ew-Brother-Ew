import 'dart:math' as math;

import '../core/format.dart';
import 'days.dart';

/// One thing on the "Last time" page: something done now and then (scooter service), or something
/// that runs out on a day (passport).
class LastThing {
  const LastThing({
    required this.id,
    required this.name,
    required this.since,
    this.days = const [],
    this.every,
    this.expires,
    this.note,
    this.place,
    this.remind = false,
  });

  final int id;
  final String name;

  /// The day it was put on the page.
  final String since;

  /// The days it was done (or renewed), the newest first.
  final List<String> days;

  /// How often, when the user said so. Otherwise it is learned: [usual].
  final Every? every;

  /// The day it runs out; null for things that are done now and then.
  final String? expires;

  final String? note;

  /// Where it is kept.
  final String? place;
  final bool remind;

  String? get last => days.isEmpty ? null : days.first;

  /// The usual number of days between two times: the middle one of the last five gaps. null until
  /// it was done twice.
  int? get usual {
    if (days.length < 2) return null;
    final gaps = [for (var i = 0; i + 1 < days.length && i < 5; i++) daysBetween(days[i + 1], days[i])]..sort();
    return gaps[gaps.length ~/ 2];
  }

  /// The day it is time again, or runs out. null when nobody can know yet.
  String? get due {
    if (expires != null) return expires;
    final from = last;
    if (from == null) return null;
    if (every case final e?) return e.after(from);
    final gap = usual;
    return gap == null ? null : daysAfter(from, gap);
  }

  /// 1 just done, 0 time again (or run out). Without a gap to go by it fades slowly, never to 0.
  double fresh(String today) {
    final end = due;
    final start = last ?? since;
    if (end == null) return 0.35 + 0.65 * math.exp(-math.max(0, daysBetween(start, today)) / 60);
    final all = math.max(1, daysBetween(start, end));
    return (daysBetween(today, end) / all).clamp(0.0, 1.0);
  }

  /// Time to do it again. Something that runs out waits from a month before, or the last quarter
  /// of a short life (milk).
  bool waiting(String today) {
    final end = due;
    if (end == null) return false;
    final left = daysBetween(today, end);
    if (expires == null) return left <= 0;
    return left <= math.min(30, math.max(0, daysBetween(last ?? since, end)) ~/ 4);
  }

  /// "6 months ago", "runs out in 7 months".
  String when(String today) {
    if (expires case final e?) {
      final left = daysBetween(today, e);
      return left < 0 ? 'ran out ${ago(-left)}' : 'runs out ${ahead(left)}';
    }
    final from = last;
    return from == null ? '' : ago(daysBetween(from, today));
  }

  /// The learned gap in words: "5 months", "day".
  String get usualText => usual == 1 ? 'day' : spanText(usual ?? 0);

  /// "every 3 months", "usually every 5 months", "on 3 Mar 2027".
  String get rhythm {
    if (expires case final e?) return 'on ${formatShortDate(e, withYear: true)}';
    if (every case final e?) return 'every ${e.label}';
    return usual == null ? 'once so far' : 'usually every $usualText';
  }

  /// The mornings to remind on, after [today]: twice, so it is a nudge and not a nag. Things that
  /// run out: a month before, a week before and on the day.
  List<String> reminders(String today) {
    final end = due;
    if (end == null) return const [];
    if (expires != null) {
      return [for (final n in const [30, 7, 0]) if (daysBetween(today, end) > n) daysAfter(end, -n)];
    }
    final over = daysBetween(end, today);
    final first = over < 0 ? 0 : over ~/ 7 + 1;
    return [daysAfter(end, 7 * first), daysAfter(end, 7 * (first + 1))];
  }
}

/// What waits comes first, then what is due soonest; things without a day to go by come last.
List<LastThing> inOrder(Iterable<LastThing> things, String today) {
  int rank(LastThing t) => t.waiting(today) ? 0 : (t.due == null ? 2 : 1);
  return [...things]..sort((a, b) {
      final by = rank(a) - rank(b);
      if (by != 0) return by;
      final day = (a.due ?? '').compareTo(b.due ?? '');
      return day != 0 ? day : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
}
