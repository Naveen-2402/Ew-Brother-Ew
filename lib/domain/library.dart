import 'dart:math';

import '../core/format.dart';
import '../core/logical_day.dart';
import 'focus.dart';

/// A focus session as a book: one page a minute. Given up = the rest of its pages stay blank.
class Book {
  const Book({
    required this.id,
    required this.start,
    required this.planned,
    required this.pages,
    required this.finished,
    this.title,
    this.taskId,
  });

  /// The book a running session is writing.
  factory Book.of(FocusRun run) => Book(
        id: run.id,
        start: run.start,
        planned: run.end.difference(run.start).inMinutes,
        pages: run.end.difference(run.start).inMinutes,
        finished: true,
        title: run.taskTitle,
      );

  final int id;
  final DateTime start;

  /// Minutes the session was set to.
  final int planned;
  final int pages;
  final bool finished;

  /// The task's title.
  final String? title;
  final int? taskId;

  DateTime get end => start.add(Duration(minutes: pages));

  /// A session without a task is named after its time: "Thursday evening".
  String get name {
    final part = switch (start.hour) {
      < 4 => 'night',
      < 12 => 'morning',
      < 17 => 'afternoon',
      < 21 => 'evening',
      _ => 'night',
    };
    return title ?? '${weekdayLong[start.weekday - 1]} $part';
  }

  int get points => finished ? sessionPoints(pages) : 0;
}

/// Points of a finished session: one for every 5 minutes. Same rule in TreatsRepository's SQL.
int sessionPoints(int minutes) => minutes ~/ 5;

/// Points of a habit milestone (streaks and lifetime counts, see milestones.dart).
const milestonePoints = 20;

/// The library's rooms, in the order they open.
enum LibraryRoom {
  hall('The front hall', 0),
  courtyard('The courtyard', 10),
  swing('The swing room', 30),
  leaves('The palm-leaf room', 75),
  stars('The star room', 150);

  const LibraryRoom(this.title, this.opensAt);

  final String title;

  /// Finished books it takes.
  final int opensAt;

  bool isOpen(int finished) => finished >= opensAt;

  LibraryRoom? get next => index + 1 < values.length ? values[index + 1] : null;

  /// The newest open room.
  static LibraryRoom current(int finished) => values.lastWhere((r) => r.isOpen(finished));

  /// The part of [finished] books (oldest first) that stands in this room.
  List<Book> shelf(List<Book> finished) =>
      isOpen(finished.length) ? finished.sublist(opensAt, min(finished.length, next?.opensAt ?? finished.length)) : const [];

  /// Children reading here: one at first, up to three as its shelf fills.
  int readers(int finished) {
    if (!isOpen(finished)) return 0;
    final size = (next?.opensAt ?? opensAt * 2) - opensAt;
    return 1 + ((finished - opensAt) * 3 ~/ size).clamp(0, 2);
  }

  String line(int finished) {
    if (!isOpen(finished)) return 'Opens with book $opensAt. ${opensAt - finished} to go.';
    final n = next;
    if (n == null) return 'Every room is open.';
    final left = n.opensAt - finished;
    return left <= 0 ? 'Its shelves are full.' : '$left more ${left == 1 ? 'book opens' : 'books open'} the next room';
  }
}

/// The books of one week (Monday to Sunday), oldest first.
class BookWeek {
  const BookWeek({required this.label, required this.books});

  final String label;
  final List<Book> books;

  int get pages => books.fold(0, (s, b) => s + b.pages);
}

/// [books] (oldest first) by week, the newest week first.
List<BookWeek> bookWeeks(List<Book> books, String today, int resetHour) {
  String monday(String key) => LogicalDay.minusDays(key, LogicalDay.parse(key).weekday - 1);
  final thisWeek = monday(today);
  final lastWeek = LogicalDay.minusDays(thisWeek, 7);
  final byWeek = <String, List<Book>>{};
  for (final b in books) {
    (byWeek[monday(LogicalDay.keyFor(b.start, resetHour))] ??= []).add(b);
  }
  return [
    for (final key in byWeek.keys.toList().reversed)
      BookWeek(
        label: key == thisWeek
            ? 'This week'
            : key == lastWeek
                ? 'Last week'
                : formatDayRange(key, LogicalDay.minusDays(key, -6)),
        books: byWeek[key]!,
      ),
  ];
}

/// How light it is outside at [t]: 0 night, 1 day, with an hour and a half of dawn and dusk.
double daylight(DateTime t) {
  final h = t.hour + t.minute / 60;
  return (h < 12 ? (h - 5.25) / 1.5 : (18.75 - h) / 1.5).clamp(0.0, 1.0);
}

/// Something the user gives themselves, for points.
class Treat {
  const Treat({required this.id, required this.title, required this.price});

  final int id;
  final String title;
  final int price;
}

class TakenTreat {
  const TakenTreat({required this.title, required this.price, required this.at});

  final String title;
  final int price;
  final DateTime at;
}
