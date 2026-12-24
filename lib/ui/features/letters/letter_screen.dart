import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../data/letters_repository.dart';
import '../../../domain/days.dart';
import '../../../domain/letters.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_parts.dart';
import '../focus/scene_tools.dart';
import '../play/game_scene.dart';
import 'letter_art.dart';

/// A letter that came back: the paper unrolls, and it asks "were you right?" if it was told to.
class LetterScreen extends StatelessWidget {
  const LetterScreen({super.key, required this.id});

  final int id;

  @override
  Widget build(BuildContext context) => NightTheme(
        child: FromData<List<Letter>>(
          load: context.read<LettersRepository>().all,
          builder: (context, letters) {
            final letter = letters?.where((l) => l.id == id).firstOrNull;
            return Scaffold(
              backgroundColor: const Color(0xFF12183A),
              body: Stack(
                fit: StackFit.expand,
                children: [
                  const StillPicture(painter: LetterNightPainter(), id: 'night', color: Color(0xFF161B42)),
                  if (letter != null) _Reading(letter: letter, right: tally(letters!)),
                ],
              ),
            );
          },
        ),
      );
}

class _Reading extends StatelessWidget {
  const _Reading({required this.letter, required this.right});

  final Letter letter;

  /// How often the user was right so far.
  final String? right;

  Future<void> _answer(BuildContext context, bool yes) async {
    HapticFeedback.mediumImpact();
    await context.read<LettersRepository>().answer(letter.id, right: yes);
  }

  Future<void> _throwAway(BuildContext context) async {
    final navigator = Navigator.of(context);
    final undo = await context.read<LettersRepository>().remove(letter.id);
    navigator.pop();
    // This widget is gone with its letter.
    if (navigator.mounted) showSnack(navigator.context, 'Letter thrown away', action: 'Undo', onAction: undo);
  }

  @override
  Widget build(BuildContext context) {
    final l = letter;
    final pad = MediaQuery.paddingOf(context);
    final days = daysBetween(l.written, l.opened ?? l.opens);
    final plain = context.type.bodyMedium?.copyWith(color: context.ew.text.withValues(alpha: 0.86));
    return ListView(
      padding: EdgeInsets.fromLTRB(0, pad.top, 0, pad.bottom + 20),
      children: [
        PageHead(title: 'Your letter', line: 'It was away ${spanText(days)}'),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Unrolls from the top.
              TweenAnimationBuilder<double>(
                tween: Tween(begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0, end: 1),
                duration: const Duration(milliseconds: 1100),
                curve: Curves.easeInOutCubic,
                builder: (context, t, child) => ClipRect(
                  clipper: _Unroll(t),
                  child: Opacity(opacity: (t * 3).clamp(0.0, 1.0), child: child),
                ),
                child: LetterPaper(
                  head: 'To me',
                  foot: formatShortDate(l.written, withYear: true),
                  body: SelectableText(l.text, style: letterInk, strutStyle: letterStrut),
                ),
              ),
              if (l.guess case final guess?) ...[
                const SizedBox(height: 18),
                PageCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Back then you thought', style: context.type.labelMedium?.copyWith(color: pageLavender)),
                      const SizedBox(height: 4),
                      Text(guess, style: context.type.titleMedium),
                      const SizedBox(height: 2),
                      Text('You were ${l.sure}% sure.', style: plain),
                      const SizedBox(height: 10),
                      if (l.right case final was?)
                        Text(
                          '${was ? 'You were right.' : 'It went differently.'}${right == null ? '' : ' $right'}',
                          style: context.type.titleMedium?.copyWith(color: was ? context.ew.good : context.ew.warn),
                        )
                      else ...[
                        Text('Were you right?', style: context.type.titleMedium),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(child: OutlinedButton(style: onDark, onPressed: () => _answer(context, true), child: const Text('Yes'))),
                            const SizedBox(width: 10),
                            Expanded(child: OutlinedButton(style: onDark, onPressed: () => _answer(context, false), child: const Text('No'))),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: pageLavender),
                onPressed: () => _throwAway(context),
                child: const Text('Throw it away'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Shows the upper part, with room for the paper's shadow at the sides.
class _Unroll extends CustomClipper<Rect> {
  const _Unroll(this.t);

  final double t;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(-30, -30, size.width + 30, (size.height + 40) * t);

  @override
  bool shouldReclip(_Unroll old) => old.t != t;
}
