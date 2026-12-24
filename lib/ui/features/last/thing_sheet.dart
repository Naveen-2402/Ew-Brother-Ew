import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../data/last_repository.dart';
import '../../../domain/days.dart';
import '../../../domain/last_time.dart';
import '../../app_controller.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_parts.dart';

/// A new thing, or change or delete [thing]. Answers true when it was deleted.
Future<bool> editThing(BuildContext context, LastThing? thing) async {
  final gone = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ThingSheet(
      thing: thing,
      repo: context.read<LastRepository>(),
      today: context.read<AppController>().today,
    ),
  );
  return gone ?? false;
}

/// A tap fills in the name; true: something that runs out.
const _ideas = [
  ('Haircut', false),
  ('Scooter service', false),
  ('New toothbrush', false),
  ('Gas cylinder', false),
  ('Blood test', false),
  ('Called an old friend', false),
  ('Passport', true),
  ('Insurance', true),
];

const _rhythms = [Every(1, Span.months), Every(3, Span.months), Every(6, Span.months), Every(1, Span.years)];

/// A name and one day are enough. How often, a note and where it is kept wait under "Add more".
class _ThingSheet extends StatefulWidget {
  const _ThingSheet({required this.thing, required this.repo, required this.today});

  final LastThing? thing;
  final LastRepository repo;
  final String today;

  @override
  State<_ThingSheet> createState() => _ThingSheetState();
}

class _ThingSheetState extends State<_ThingSheet> {
  late final _name = TextEditingController(text: widget.thing?.name);
  late final _note = TextEditingController(text: widget.thing?.note);
  late final _place = TextEditingController(text: widget.thing?.place);
  late bool _runsOut = widget.thing?.expires != null;
  late String _day = widget.thing?.last ?? widget.today;
  late String? _expires = widget.thing?.expires;
  late Every? _every = widget.thing?.every;
  late bool _more = _every != null || _note.text.isNotEmpty || _place.text.isNotEmpty;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    _place.dispose();
    super.dispose();
  }

  bool get _ready => !_saving && _name.text.trim().isNotEmpty && (!_runsOut || _expires != null);

  Future<void> _save() async {
    setState(() => _saving = true);
    await widget.repo.save(
      widget.thing,
      name: _name.text,
      day: _runsOut ? null : _day,
      every: _runsOut ? null : _every,
      expires: _runsOut ? _expires : null,
      note: _note.text,
      place: _place.text,
      today: widget.today,
    );
    if (mounted) Navigator.of(context).pop(false);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Delete this?'),
        content: const Text('The days you did it go too.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Keep')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: context.ew.bad),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final navigator = Navigator.of(context);
    await widget.repo.remove(widget.thing!.id);
    navigator.pop(true);
  }

  Future<void> _pickDay() async {
    final day = await pickDay(context, first: '1990-01-01', last: widget.today, at: _day, help: 'The last time you did it');
    if (day != null && mounted) setState(() => _day = day);
  }

  Future<void> _pickEnd() async {
    final day = await pickDay(context, first: '2000-01-01', last: '2100-12-31', at: _expires ?? widget.today, help: 'The day it runs out');
    if (day != null && mounted) setState(() => _expires = day);
  }

  Future<void> _pickRhythm() async {
    final every = await showDialog<Every>(context: context, builder: (_) => _RhythmDialog(start: _every));
    if (every != null && mounted) setState(() => _every = every);
  }

  Widget _chip(String label, bool on, VoidCallback onTap) => ChoiceChip(
        label: Text(label),
        showCheckmark: false,
        selected: on,
        onSelected: (_) => onTap(),
      );

  @override
  Widget build(BuildContext context) {
    final yesterday = daysAfter(widget.today, -1);
    final own = _every != null && !_rhythms.contains(_every);
    final other = _day != widget.today && _day != yesterday;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.thing == null ? 'What is it?' : 'Change it', style: context.type.headlineSmall),
            const SizedBox(height: 14),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 40,
              decoration: const InputDecoration(hintText: 'Scooter service, passport...', counterText: ''),
              onChanged: (_) => setState(() {}),
            ),
            if (widget.thing == null && _name.text.isEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final (name, ends) in _ideas)
                    ActionChip(
                      label: Text(name),
                      onPressed: () => setState(() {
                        _name.text = name;
                        _runsOut = ends;
                      }),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: false, label: Text('I do it')),
                ButtonSegment(value: true, label: Text('It runs out')),
              ],
              selected: {_runsOut},
              onSelectionChanged: (s) => setState(() => _runsOut = s.first),
            ),
            const SizedBox(height: 14),
            Text(_runsOut ? 'When does it run out?' : 'When was the last time?', style: context.type.titleMedium),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: _runsOut
                  ? [_chip(_expires == null ? 'Pick the day' : formatShortDate(_expires!, withYear: true), _expires != null, _pickEnd)]
                  : [
                      _chip('Today', _day == widget.today, () => setState(() => _day = widget.today)),
                      _chip('Yesterday', _day == yesterday, () => setState(() => _day = yesterday)),
                      _chip(other ? formatShortDate(_day, withYear: true) : 'Pick a day', other, _pickDay),
                    ],
            ),
            if (!_more)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => _more = true),
                  child: Text(_runsOut ? 'Add a note' : 'Add more: how often, a note'),
                ),
              )
            else ...[
              if (!_runsOut) ...[
                const SizedBox(height: 14),
                Text('How often?', style: context.type.titleMedium),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  children: [
                    _chip('Learn it', _every == null, () => setState(() => _every = null)),
                    for (final e in _rhythms) _chip(e.text.startsWith('1 ') ? '1 ${e.label}' : e.label, _every == e, () => setState(() => _every = e)),
                    _chip(own ? 'Every ${_every!.label}' : 'Other', own, _pickRhythm),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: _note,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 200,
                minLines: 1,
                maxLines: 4,
                decoration: const InputDecoration(hintText: 'Note: oil changed, brake pads next time', counterText: ''),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _place,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 80,
                decoration: const InputDecoration(hintText: 'Where you keep it: blue file, top drawer', counterText: ''),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton(onPressed: _ready ? _save : null, child: const Text('Save')),
            if (widget.thing != null)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: context.ew.bad),
                onPressed: _delete,
                child: const Text('Delete'),
              ),
          ],
        ),
      ),
    );
  }
}

/// "Every 45 days".
class _RhythmDialog extends StatefulWidget {
  const _RhythmDialog({required this.start});

  final Every? start;

  @override
  State<_RhythmDialog> createState() => _RhythmDialogState();
}

class _RhythmDialogState extends State<_RhythmDialog> {
  late final _count = TextEditingController(text: '${widget.start?.n ?? 2}');
  late Span _span = widget.start?.span ?? Span.weeks;

  @override
  void dispose() {
    _count.dispose();
    super.dispose();
  }

  void _done() {
    final n = int.tryParse(_count.text.trim());
    if (n == null || n < 1 || n > 999) {
      showSnack(context, 'A number from 1 to 999.');
      return;
    }
    Navigator.of(context).pop(Every(n, _span));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Every'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _count,
              keyboardType: TextInputType.number,
              maxLength: 3,
              textAlign: TextAlign.center,
              decoration: const InputDecoration(counterText: ''),
              onSubmitted: (_) => _done(),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                for (final s in Span.values)
                  ChoiceChip(
                    label: Text(s.name),
                    showCheckmark: false,
                    selected: _span == s,
                    onSelected: (_) => setState(() => _span = s),
                  ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
          TextButton(onPressed: _done, child: const Text('Done')),
        ],
      );
}
