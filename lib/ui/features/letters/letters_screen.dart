import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../data/letters_repository.dart';
import '../../../domain/letters.dart';
import '../../../domain/models.dart' show LettersLook;
import '../../app_controller.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_parts.dart';
import '../focus/scene_tools.dart';
import '../play/game_scene.dart';
import 'letter_screen.dart';
import 'post_scene.dart';
import 'sea_scene.dart';
import 'write_screen.dart';

void openLetters(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LettersScreen()));

/// Letters to oneself: written, sealed, and back on a day picked or on a surprise day. Bottles at
/// sea or the village post office (Settings).
class LettersScreen extends StatelessWidget {
  const LettersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final (today, look) = context.select<AppController, (String, LettersLook)>((a) => (a.today, a.settings.lettersLook));
    return NightTheme(
      child: FromData<List<Letter>>(
        load: context.read<LettersRepository>().all,
        builder: (context, letters) => _Letters(letters: letters, today: today, look: look),
      ),
    );
  }
}

class _Letters extends StatefulWidget {
  const _Letters({required this.letters, required this.today, required this.look});

  /// null: not read yet.
  final List<Letter>? letters;
  final String today;
  final LettersLook look;

  @override
  State<_Letters> createState() => _LettersState();
}

class _LettersState extends State<_Letters> {
  /// The letter just sealed.
  int? _sent;

  LettersRepository get _repo => context.read<LettersRepository>();

  Future<void> _write() async {
    final id = await Navigator.of(context).push(MaterialPageRoute<int>(builder: (_) => const WriteScreen()));
    if (id != null && mounted) setState(() => _sent = id);
  }

  /// It came back: open it.
  Future<void> _open(Letter l) async {
    HapticFeedback.mediumImpact();
    // The page first: the bottle is gone from the sand when the user comes back.
    final reading = Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LetterScreen(id: l.id)));
    await _repo.open(l.id, widget.today);
    await reading;
  }

  /// Still closed: only when it comes back, and a way to be rid of it.
  Future<void> _peek(Letter l) async {
    final away = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(l.surprise ? 'Back on a surprise day' : 'Back ${_inWords(l)}'),
        content: Text('You wrote it on ${formatShortDate(l.written, withYear: true)}. It stays closed until it comes back.'),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: context.ew.bad),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Throw it away'),
          ),
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Leave it')),
        ],
      ),
    );
    if (away != true || !mounted) return;
    final undo = await _repo.remove(l.id);
    if (mounted) showSnack(context, 'Letter thrown away', action: 'Undo', onAction: undo);
  }

  /// "in 12 days, on 6 Jan 2027".
  String _inWords(Letter l) {
    final when = l.when(widget.today);
    final date = formatShortDate(l.opens, withYear: true);
    return when == date ? 'on $date' : '$when, on $date';
  }

  Future<void> _all() async {
    final l = await showModalBottomSheet<Letter>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _AllLetters(letters: widget.letters ?? const [], today: widget.today),
    );
    if (l == null || !mounted) return;
    if (l.isBack(widget.today)) {
      await _open(l);
    } else if (l.isAway(widget.today)) {
      await _peek(l);
    } else {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LetterScreen(id: l.id)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final letters = widget.letters ?? const <Letter>[];
    final sea = widget.look == LettersLook.sea;
    final away = [for (final l in letters) if (l.isAway(widget.today)) l];
    final back = [for (final l in letters) if (l.isBack(widget.today)) l];
    final onWay = sea ? 'at sea' : 'on the way';
    return Scaffold(
      backgroundColor: const Color(0xFF12183A),
      body: SceneFit(
        minHeight: 620,
        builder: (size, padding) => Stack(
          fit: StackFit.expand,
          children: [
            if (sea)
              SeaScene(
                away: away,
                back: back,
                today: widget.today,
                sent: _sent,
                size: size,
                padding: padding,
                onAway: _peek,
                onBack: _open,
              )
            else
              PostScene(
                away: away,
                back: back,
                today: widget.today,
                sent: _sent,
                padding: padding,
                onAway: _peek,
                onMany: _all,
                onBack: _open,
              ),
            Positioned(
              left: 0,
              right: 0,
              top: padding.top,
              child: PageHead(
                title: 'Letters',
                line: letters.isEmpty
                    ? 'To you, from you'
                    : '${away.length} $onWay${back.isEmpty ? '' : ', ${back.length} came back'}',
                button: 'Write',
                onButton: _write,
              ),
            ),
            if (widget.letters != null)
              Positioned(
                left: 24,
                right: 24,
                bottom: padding.bottom + 6,
                child: letters.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.only(bottom: 30),
                        child: Column(
                          children: [
                            Text(
                              'Write to yourself and ${sea ? 'let the sea keep it' : 'leave it at the post office'}. It comes back on the day you pick.',
                              textAlign: TextAlign.center,
                              style: skyText(15, 520, height: 1.4),
                            ),
                            const SizedBox(height: 14),
                            FilledButton(onPressed: _write, child: const Text('Write the first one')),
                          ],
                        ),
                      )
                    : Center(
                        child: TextButton(
                          style: TextButton.styleFrom(foregroundColor: EwColors.dark.text),
                          onPressed: _all,
                          child: Text(letters.length == 1 ? 'Your letter' : 'All ${letters.length} letters'),
                        ),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Every letter: what came back, what was read, what is on its way. A tap answers with it.
class _AllLetters extends StatelessWidget {
  const _AllLetters({required this.letters, required this.today});

  final List<Letter> letters;
  final String today;

  @override
  Widget build(BuildContext context) {
    final read = [for (final l in letters.reversed) if (l.opened != null) l];
    final list = [
      for (final l in letters) if (l.isBack(today)) l,
      ...read,
      // Surprises last: their place in the list would say when they come.
      for (final l in letters) if (l.isAway(today) && !l.surprise) l,
      for (final l in letters) if (l.isAway(today) && l.surprise) l,
    ];
    final right = tally(letters);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.paddingOf(context).bottom),
        children: [
          Text('Your letters', style: context.type.titleLarge),
          if (right != null) Text(right, style: context.type.bodySmall),
          const SizedBox(height: 4),
          for (final l in list)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                l.opened != null ? Icons.drafts_outlined : (l.isBack(today) ? Icons.mark_email_unread_rounded : Icons.mail_lock_outlined),
                color: l.isBack(today) ? context.ew.good : null,
              ),
              title: Text(
                l.opened != null ? l.text.split('\n').first : (l.isBack(today) ? 'It came back' : 'Closed'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                'Written ${formatShortDate(l.written, withYear: true)}${l.isAway(today) ? ', back ${l.surprise ? 'on ' : ''}${l.when(today)}' : ''}',
              ),
              onTap: () => Navigator.of(context).pop(l),
            ),
        ],
      ),
    );
  }
}
