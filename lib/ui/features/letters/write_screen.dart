import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../data/letters_repository.dart';
import '../../../data/settings_keys.dart';
import '../../../domain/days.dart';
import '../../../domain/letters.dart';
import '../../app_controller.dart';
import '../../core/theme.dart';
import '../../core/widgets/page_parts.dart';
import '../focus/scene_tools.dart';
import '../play/game_scene.dart';
import 'letter_art.dart';

/// Write a letter, say when it should come back, seal it. Answers with the letter's id. What was
/// begun and not sealed is kept for the next time.
class WriteScreen extends StatelessWidget {
  const WriteScreen({super.key});

  @override
  Widget build(BuildContext context) => const NightTheme(child: _Write());
}

enum _When {
  month('1 month', 'To me, in a month', Every(1, Span.months)),
  half('6 months', 'To me, in six months', Every(6, Span.months)),
  year('1 year', 'To me, in one year', Every(1, Span.years)),
  day('Pick a day', '', null),
  surprise('Surprise me', 'To me, some day within a year', null);

  const _When(this.label, this.head, this.after);

  final String label;
  final String head;
  final Every? after;
}

class _Write extends StatefulWidget {
  const _Write();

  @override
  State<_Write> createState() => _WriteState();
}

class _WriteState extends State<_Write> {
  late final AppController _app = context.read<AppController>();
  late final _text = TextEditingController(text: _app.settings.letterDraft);
  final _guess = TextEditingController();
  late final AppLifecycleListener _life;
  _When _when = _When.year;
  String? _day;
  bool _ask = false;
  double _sure = 70;
  bool _sealing = false;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onHide: _keep);
  }

  @override
  void dispose() {
    _life.dispose();
    _text.dispose();
    _guess.dispose();
    super.dispose();
  }

  /// Left before it was sealed.
  void _keep() {
    if (_sealing || _text.text == _app.settings.letterDraft) return;
    _app.remember({SettingsKeys.letterDraft: _text.text});
  }

  Future<void> _choose(_When w) async {
    if (w == _When.day) {
      final tomorrow = daysAfter(_app.today, 1);
      final day = await pickDay(
        context,
        first: tomorrow,
        last: '2100-12-31',
        at: _day ?? tomorrow,
        help: 'When should it come back?',
      );
      if (day == null || !mounted) return;
      _day = day;
    }
    HapticFeedback.selectionClick();
    setState(() => _when = w);
  }

  Future<void> _seal() async {
    setState(() => _sealing = true);
    HapticFeedback.mediumImpact();
    final navigator = Navigator.of(context);
    final repo = context.read<LettersRepository>();
    final today = _app.today;
    final guess = _guess.text.trim();
    final id = await repo.seal(
      text: _text.text,
      today: today,
      opens: switch (_when) {
        _When.day => _day!,
        _When.surprise => surpriseDay(today, math.Random()),
        final w => w.after!.after(today),
      },
      surprise: _when == _When.surprise,
      guess: _ask ? guess : null,
      sure: _sure.round(),
    );
    await _app.remember({SettingsKeys.letterDraft: ''});
    if (mounted) await needNotifications(context);
    navigator.pop(id);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final pad = MediaQuery.paddingOf(context);
    final ready = !_sealing && _text.text.trim().isNotEmpty && (!_ask || _guess.text.trim().isNotEmpty);
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _keep();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF12183A),
        body: Stack(
          fit: StackFit.expand,
          children: [
            const StillPicture(painter: LetterNightPainter(), id: 'night', color: Color(0xFF161B42)),
            ListView(
              padding: EdgeInsets.fromLTRB(0, pad.top, 0, pad.bottom + 20),
              children: [
                const PageHead(title: 'Write a letter'),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LetterPaper(
                        head: _when == _When.day ? 'To me, on ${formatShortDate(_day!, withYear: true)}' : _when.head,
                        foot: formatShortDate(_app.today, withYear: true),
                        body: TextField(
                          controller: _text,
                          style: letterInk,
                          strutStyle: letterStrut,
                          cursorColor: inkBrown,
                          minLines: 7,
                          maxLines: null,
                          maxLength: 5000,
                          keyboardType: TextInputType.multiline,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(
                            isCollapsed: true,
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.zero,
                            counterText: '',
                            hintText: 'What is going on today, and what should you remember?',
                            hintMaxLines: 3,
                            hintStyle: letterInk.copyWith(color: const Color(0x8C7A5A48)),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text('When should it come back?', style: context.type.titleMedium),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final w in _When.values)
                            ChoiceChip(
                              label: Text(
                                w == _When.day && _day != null ? formatShortDate(_day!, withYear: true) : w.label,
                              ),
                              showCheckmark: false,
                              selected: _when == w,
                              onSelected: (_) => _choose(w),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      PageCard(
                        padding: const EdgeInsets.fromLTRB(18, 8, 14, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            MergeSemantics(
                              child: Row(
                                children: [
                                  Expanded(child: Text('Ask me then: was I right?', style: context.type.titleMedium)),
                                  Switch(value: _ask, onChanged: (v) => setState(() => _ask = v)),
                                ],
                              ),
                            ),
                            if (_ask) ...[
                              const SizedBox(height: 4),
                              TextField(
                                controller: _guess,
                                textCapitalization: TextCapitalization.sentences,
                                maxLength: 120,
                                decoration: const InputDecoration(hintText: 'I will like the new job more', counterText: ''),
                                onChanged: (_) => setState(() {}),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Text('How sure?', style: context.type.bodyMedium?.copyWith(color: pageLavender)),
                                  Expanded(
                                    child: Slider(
                                      min: 50,
                                      max: 100,
                                      divisions: 10,
                                      value: _sure,
                                      semanticFormatterCallback: (v) => '${v.round()} percent',
                                      onChanged: (v) => setState(() => _sure = v),
                                    ),
                                  ),
                                  Text('${_sure.round()}%', style: context.type.titleMedium),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      FilledButton(onPressed: ready ? _seal : null, child: const Text('Seal it and let it go')),
                      const SizedBox(height: 10),
                      Text(
                        'You cannot read it again until it comes back.',
                        textAlign: TextAlign.center,
                        style: context.type.bodySmall?.copyWith(color: c.text.withValues(alpha: 0.7)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
