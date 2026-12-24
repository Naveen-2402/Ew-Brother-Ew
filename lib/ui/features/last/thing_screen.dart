import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../data/last_repository.dart';
import '../../../domain/last_time.dart';
import '../../../domain/models.dart' show LastLook;
import '../../app_controller.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_parts.dart';
import '../focus/scene_tools.dart';
import '../play/game_scene.dart';
import 'last_scene.dart';
import 'thing_sheet.dart';

void openThing(BuildContext context, int id) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ThingScreen(id: id)));

/// One thing: when it was done, how often, a note and where it is kept, and "Did it today".
class ThingScreen extends StatelessWidget {
  const ThingScreen({super.key, required this.id});

  final int id;

  @override
  Widget build(BuildContext context) {
    final (today, look) = context.select<AppController, (String, LastLook)>((a) => (a.today, a.settings.lastLook));
    return NightTheme(
      child: FromData<List<LastThing>>(
        load: context.read<LastRepository>().all,
        builder: (context, things) {
          final thing = things?.where((t) => t.id == id).firstOrNull;
          return Scaffold(
            backgroundColor: const Color(0xFF14183A),
            body: Stack(
              fit: StackFit.expand,
              children: [
                StillPicture(painter: LastBackPainter(look), id: look, color: const Color(0xFF14183A)),
                if (thing != null) _Thing(thing: thing, today: today, look: look),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Thing extends StatelessWidget {
  const _Thing({required this.thing, required this.today, required this.look});

  final LastThing thing;
  final String today;
  final LastLook look;

  Future<void> _did(BuildContext context, String day, {String? expires}) async {
    HapticFeedback.mediumImpact();
    final undo = await context.read<LastRepository>().did(thing, day, today, expires: expires);
    if (!context.mounted) return;
    final said = expires == null ? formatDayKey(day, today, inline: true) : formatShortDate(expires, withYear: true);
    showSnack(context, expires == null ? 'Noted: $said' : 'Good until $said', action: 'Undo', onAction: undo);
  }

  Future<void> _anotherDay(BuildContext context) async {
    final day = await pickDay(context, first: '1990-01-01', last: today, at: today, help: 'When did you do it?');
    if (day != null && context.mounted) await _did(context, day);
  }

  /// A new one: until when.
  Future<void> _renew(BuildContext context) async {
    final day = await pickDay(context, first: today, last: '2100-12-31', at: today, help: 'When does the new one run out?');
    if (day != null && context.mounted) await _did(context, today, expires: day);
  }

  Future<void> _remind(BuildContext context) async {
    HapticFeedback.selectionClick();
    final on = !thing.remind;
    await context.read<LastRepository>().setRemind(thing, today, on: on);
    if (on && context.mounted) await needNotifications(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final t = thing;
    final waits = t.waiting(today);
    final last = t.last;
    final due = t.due;
    final reminders = t.reminders(today);
    final plain = context.type.bodyMedium?.copyWith(color: c.text.withValues(alpha: 0.86));
    final sentence = switch (t) {
      LastThing(expires: != null) => last == null ? null : 'Renewed ${formatDayKey(last, today, inline: true)}.',
      LastThing(every: != null) => 'You want it every ${t.every!.label}.',
      LastThing(usual: != null) => 'You usually do it every ${t.usualText}.',
      _ => 'Do it once more and your usual gap shows here.',
    };
    return ListView(
      padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top, 0, MediaQuery.paddingOf(context).bottom + 24),
      children: [
        const PageHead(title: 'Last time'),
        SizedBox(
          height: 250,
          child: ThingPicture(look: look, fresh: t.fresh(today), waiting: waits, seed: t.id),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.name, style: context.type.headlineSmall),
                    const SizedBox(height: 4),
                    Text(
                      t.expires == null
                          ? '${_capital(t.when(today))}${last == null ? '' : ', on ${formatShortDate(last, withYear: true)}'}'
                          : '${_capital(t.when(today))}, ${t.rhythm}',
                      style: context.type.titleMedium?.copyWith(color: waits ? c.warn : pageLavender),
                    ),
                    const SizedBox(height: 2),
                    if (sentence != null) Text(sentence, style: plain),
                    if (t.expires == null && due != null && !waits)
                      Text('Next around ${formatShortDate(due, withYear: true)}.', style: plain),
                    if (t.days.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      _Times(days: t.days.take(4).toList().reversed.toList(), today: today, waits: waits),
                    ],
                    if (t.note case final note?) ...[const SizedBox(height: 14), Text(note, style: plain)],
                    if (t.place case final place?) ...[const SizedBox(height: 6), Text('Kept: $place', style: plain)],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        if (reminders.isNotEmpty)
                          ChoiceChip(
                            avatar: Icon(t.remind ? Icons.notifications_active_rounded : Icons.notifications_none_rounded, size: 18),
                            label: Text('${t.remind ? 'Reminder' : 'Remind me'} on ${formatShortDate(reminders.first, withYear: true)}'),
                            showCheckmark: false,
                            selected: t.remind,
                            onSelected: (_) => _remind(context),
                          ),
                        ActionChip(
                          label: const Text('Edit'),
                          onPressed: () async {
                            // Deleted, this widget is gone before the page.
                            final navigator = Navigator.of(context);
                            if (await editThing(context, t)) navigator.pop();
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              if (t.expires == null) ...[
                FilledButton(
                  onPressed: last == today ? null : () => _did(context, today),
                  child: Text(last == today ? 'Done today' : 'Did it today'),
                ),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: pageLavender),
                  onPressed: () => _anotherDay(context),
                  child: const Text('Another day'),
                ),
              ] else
                FilledButton(onPressed: () => _renew(context), child: const Text('I have a new one')),
            ],
          ),
        ),
      ],
    );
  }
}

String _capital(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// The last times it was done, up to now.
class _Times extends StatelessWidget {
  const _Times({required this.days, required this.today, required this.waits});

  /// Oldest first.
  final List<String> days;
  final String today;
  final bool waits;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final far = days.first.substring(0, 4) != today.substring(0, 4);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, day) in days.indexed)
          Expanded(
            child: _Stop(
              label: far ? '${formatShortDate(day)}\n${day.substring(0, 4)}' : formatShortDate(day),
              color: pageLavender,
              painter: _StopPainter(before: i > 0, dots: i == days.length - 1, color: c.good, after: waits ? c.warn : pageLavender),
            ),
          ),
        Expanded(
          child: _Stop(
            label: 'now',
            color: waits ? c.warn : pageLavender,
            painter: _StopPainter(color: null, after: waits ? c.warn : pageLavender),
          ),
        ),
      ],
    );
  }
}

class _Stop extends StatelessWidget {
  const _Stop({required this.label, required this.color, required this.painter});

  final String label;
  final Color color;
  final CustomPainter painter;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          SizedBox(height: 14, width: double.infinity, child: CustomPaint(painter: painter)),
          const SizedBox(height: 4),
          Text(label, textAlign: TextAlign.center, style: context.type.labelMedium?.copyWith(color: color)),
        ],
      );
}

/// A dot on the line of times. Without a [color] it is "now": only the dotted way to it.
class _StopPainter extends CustomPainter {
  const _StopPainter({this.before = false, this.dots = false, required this.color, required this.after});

  /// The line comes from the time before.
  final bool before;

  /// The way on is dotted: nothing happened since.
  final bool dots;
  final Color? color;
  final Color after;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final mid = size.width / 2;
    final line = Paint()
      ..color = const Color(0x38FFFFFF)
      ..strokeWidth = 3;
    final dot = Paint()..color = after;
    void dotted(double from, double to) {
      for (var x = from; x < to; x += 8) {
        canvas.drawCircle(Offset(x, y), 1.6, dot);
      }
    }

    final own = color;
    if (own == null) {
      dotted(4, mid + 1);
      return;
    }
    if (before) canvas.drawLine(Offset(0, y), Offset(mid, y), line);
    if (dots) {
      dotted(mid + 12, size.width);
    } else {
      canvas.drawLine(Offset(mid, y), Offset(size.width, y), line);
    }
    canvas.drawCircle(Offset(mid, y), 6, Paint()..color = own);
  }

  @override
  bool shouldRepaint(_StopPainter old) =>
      old.before != before || old.dots != dots || old.color != color || old.after != after;
}
