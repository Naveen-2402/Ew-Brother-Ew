import 'dart:math' as math;

import '../core/logical_day.dart';

/// Counting in days, weeks, months and years, on day keys ("yyyy-MM-dd").

enum Span { days, weeks, months, years }

/// "Every 3 months". Stored as "3 months".
class Every {
  const Every(this.n, this.span);

  final int n;
  final Span span;

  /// null when [text] is empty or not one of ours.
  static Every? read(String? text) {
    final p = (text ?? '').split(' ');
    final n = int.tryParse(p.first);
    final span = p.length == 2 ? Span.values.asNameMap()[p[1]] : null;
    return n == null || n < 1 || span == null ? null : Every(n, span);
  }

  String get text => '$n ${span.name}';

  /// "month", "3 months".
  String get label => n == 1 ? span.name.substring(0, span.name.length - 1) : text;

  /// The day this long after [day]. The 31st becomes the last day of a shorter month.
  String after(String day) {
    final d = LogicalDay.parse(day);
    final months = switch (span) { Span.months => n, Span.years => 12 * n, _ => 0 };
    if (months == 0) return daysAfter(day, span == Span.weeks ? 7 * n : n);
    final last = DateTime(d.year, d.month + months + 1, 0).day;
    return LogicalDay.format(DateTime(d.year, d.month + months, math.min(d.day, last), 12));
  }

  @override
  bool operator ==(Object other) => other is Every && other.n == n && other.span == span;

  @override
  int get hashCode => Object.hash(n, span);
}

String daysAfter(String day, int n) => LogicalDay.minusDays(day, -n);

/// "1 day", "12 days", "5 weeks", "3 months", "1 year": as exact as a person would say it.
String spanText(int days) {
  if (days < 21) return days == 1 ? '1 day' : '$days days';
  if (days < 60) return '${(days / 7).round()} weeks';
  final months = (days / 30.44).round();
  if (months < 12 || (months < 24 && months != 12)) return '$months months';
  final years = (months / 12).round();
  return years == 1 ? '1 year' : '$years years';
}

/// "today", "yesterday", "6 months ago".
String ago(int days) => switch (days) { <= 0 => 'today', 1 => 'yesterday', _ => '${spanText(days)} ago' };

/// "today", "tomorrow", "in 3 months".
String ahead(int days) => switch (days) { <= 0 => 'today', 1 => 'tomorrow', _ => 'in ${spanText(days)}' };
