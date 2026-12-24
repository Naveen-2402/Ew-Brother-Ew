import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../../core/format.dart';
import '../../../../core/logical_day.dart';
import '../../../../data/treats_repository.dart';
import '../../../../domain/library.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/celebrate.dart';
import '../../../core/widgets/common.dart';
import '../scene_tools.dart';
import 'jar_art.dart';
import 'library_view_model.dart';

const _board = Color(0xFF123440);
const _soft = Color(0xFFB9D0D2);

/// The little shop by the library: a sweet jar for each of the user's own treats, filling up as
/// focus and habits earn points.
class TreatsScreen extends StatelessWidget {
  const TreatsScreen({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: LibraryViewModel.of,
        child: const NightTheme(child: _TreatsView()),
      );
}

class _TreatsView extends StatelessWidget {
  const _TreatsView();

  static const _ideas = [('Tea and murukku', 15), ('One episode', 30), ('Biryani night', 120)];

  Future<void> _take(BuildContext context, Treat t) async {
    final repo = context.read<TreatsRepository>();
    doubleHaptic();
    final row = await repo.take(t);
    if (!context.mounted) return;
    showSnack(context, 'Enjoy it: ${t.title}.', action: 'Undo', onAction: () => repo.undo(row));
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<LibraryViewModel>();
    final ink = EwColors.dark.text;
    final top = MediaQuery.paddingOf(context).top;
    // The last jar is the empty one that adds a treat.
    final jars = <Treat?>[...vm.treats, null];
    return Scaffold(
      backgroundColor: _board,
      body: CustomPaint(
        painter: const _BoardsPainter(),
        child: Stack(
          children: [
            if (vm.loaded)
              ListView(
                padding: EdgeInsets.fromLTRB(0, top + 96, 0, MediaQuery.paddingOf(context).bottom + 28),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('My treats', style: ewText(20, 700, color: ink)),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text('${vm.points}', style: ewText(64, 800, width: 75, color: ink, height: 1.1)),
                            const SizedBox(width: 10),
                            Flexible(child: Text('points to spend', style: ewText(17, 600, color: ink))),
                          ],
                        ),
                        Text(
                          '5 minutes of a finished session is 1 point. A habit milestone is $milestonePoints.',
                          style: ewText(13.5, 460, color: _soft, height: 1.3),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 26),
                  for (var i = 0; i < jars.length; i += 2)
                    _JarShelf(
                      jars: jars.sublist(i, math.min(i + 2, jars.length)),
                      points: vm.points,
                      onTake: (t) => _take(context, t),
                    ),
                  if (vm.treats.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Or start with one of these', style: ewText(15, 600, color: ink)),
                          const SizedBox(height: 8),
                          for (final (title, price) in _ideas)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(title, style: ewText(16, 520, color: ink)),
                              subtitle: Text('$price points', style: ewText(13, 460, color: _soft)),
                              trailing: Icon(Icons.add_rounded, color: ink),
                              onTap: () => context.read<TreatsRepository>().save(title, price),
                            ),
                        ],
                      ),
                    ),
                  if (vm.taken.isNotEmpty) _Taken(taken: vm.taken),
                ],
              ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: top + 60 + AwningPainter.shadow,
              child: const IgnorePointer(child: CustomPaint(painter: AwningPainter())),
            ),
            Positioned(
              left: 8,
              top: top + 4,
              child: IconButton(
                tooltip: 'Back',
                style: IconButton.styleFrom(backgroundColor: _board, foregroundColor: ink),
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The shop's back wall: painted boards.
class _BoardsPainter extends CustomPainter {
  const _BoardsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final gap = Paint()
      ..color = const Color(0x38000000)
      ..strokeWidth = 1.5;
    for (var x = 44.0; x < size.width; x += 44) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gap);
    }
  }

  @override
  bool shouldRepaint(_BoardsPainter old) => false;
}

class _ShelfPainter extends CustomPainter {
  const _ShelfPainter();

  @override
  void paint(Canvas canvas, Size size) => paintPlank(canvas, Offset.zero & size, const Color(0xFF2A7F86));

  @override
  bool shouldRepaint(_ShelfPainter old) => false;
}

/// Two jars on a board, what they are and what they cost under it.
class _JarShelf extends StatelessWidget {
  const _JarShelf({required this.jars, required this.points, required this.onTake});

  final List<Treat?> jars;
  final int points;
  final ValueChanged<Treat> onTake;

  @override
  Widget build(BuildContext context) {
    Widget pair(List<Widget> cells) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final c in cells) Expanded(child: c),
              if (cells.length == 1) const Spacer(),
            ],
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(
        children: [
          pair([for (final t in jars) _Jar(treat: t, points: points)]),
          const CustomPaint(painter: _ShelfPainter(), child: SizedBox(height: 16, width: double.infinity)),
          const SizedBox(height: 10),
          pair([for (final t in jars) _Price(treat: t, points: points, onTake: onTake)]),
        ],
      ),
    );
  }
}

class _Jar extends StatelessWidget {
  const _Jar({required this.treat, required this.points});

  final Treat? treat;
  final int points;

  @override
  Widget build(BuildContext context) {
    final t = treat;
    final fill = t == null ? 0.0 : (points / t.price).clamp(0.0, 1.0);
    return Semantics(
      button: true,
      label: t == null ? 'Add a treat' : 'Change ${t.title}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _editTreat(context, t),
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: fill),
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 800),
            curve: Curves.easeOutCubic,
            builder: (_, v, child) => CustomPaint(
              painter: JarPainter(id: t?.id ?? 0, fill: v),
              child: child,
            ),
            child: SizedBox(
              width: 98,
              height: 126,
              child: t == null
                  ? Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: Icon(Icons.add_rounded, size: 38, color: EwColors.dark.text),
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _Price extends StatelessWidget {
  const _Price({required this.treat, required this.points, required this.onTake});

  final Treat? treat;
  final int points;
  final ValueChanged<Treat> onTake;

  @override
  Widget build(BuildContext context) {
    final t = treat;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        children: [
          Text(
            t?.title ?? 'Add a treat',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: ewText(16, 640, color: EwColors.dark.text, height: 1.2),
          ),
          if (t != null) ...[
            const SizedBox(height: 6),
            if (points >= t.price)
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(120, 48)),
                onPressed: () => onTake(t),
                child: Text('Take it, ${t.price}'),
              )
            else
              Text(
                '${t.price - points} more of ${t.price}',
                textAlign: TextAlign.center,
                style: ewText(13.5, 500, color: _soft),
              ),
          ],
        ],
      ),
    );
  }
}

class _Taken extends StatelessWidget {
  const _Taken({required this.taken});

  final List<TakenTreat> taken;

  @override
  Widget build(BuildContext context) {
    final today = LogicalDay.format(DateTime.now());
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Taken', style: ewText(17, 680, color: EwColors.dark.text)),
          const SizedBox(height: 6),
          for (final t in taken)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ewText(15, 500, color: EwColors.dark.text),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${formatDayKey(LogicalDay.format(t.at), today)}, ${t.price} points',
                    style: ewText(13, 460, color: _soft),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// New treat, or change or remove [treat].
Future<void> _editTreat(BuildContext context, Treat? treat) {
  final repo = context.read<TreatsRepository>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _TreatSheet(treat: treat, repo: repo),
  );
}

class _TreatSheet extends StatefulWidget {
  const _TreatSheet({required this.treat, required this.repo});

  final Treat? treat;
  final TreatsRepository repo;

  @override
  State<_TreatSheet> createState() => _TreatSheetState();
}

class _TreatSheetState extends State<_TreatSheet> {
  late final _title = TextEditingController(text: widget.treat?.title);
  late int _price = widget.treat?.price ?? 30;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _step(int by) {
    HapticFeedback.selectionClick();
    setState(() => _price = (_price + by).clamp(5, 1000));
  }

  Future<void> _save() async {
    await widget.repo.save(_title.text.trim(), _price, id: widget.treat?.id);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _remove() async {
    await widget.repo.remove(widget.treat!.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final sessions = (_price / sessionPoints(25)).ceil();
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.treat == null ? 'New treat' : 'Change treat', style: context.type.headlineSmall),
            const SizedBox(height: 16),
            TextField(
              controller: _title,
              autofocus: widget.treat == null,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 40,
              decoration: const InputDecoration(hintText: 'Something you like', counterText: ''),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                IconButton.filledTonal(
                  tooltip: '5 points less',
                  onPressed: _price > 5 ? () => _step(-5) : null,
                  icon: const Icon(Icons.remove_rounded),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text('$_price points', style: context.type.titleLarge),
                      Text(
                        'About $sessions ${sessions == 1 ? 'session' : 'sessions'} of 25 minutes',
                        textAlign: TextAlign.center,
                        style: context.type.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: '5 points more',
                  onPressed: _price < 1000 ? () => _step(5) : null,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            const SizedBox(height: 18),
            FilledButton(onPressed: _title.text.trim().isEmpty ? null : _save, child: const Text('Save')),
            if (widget.treat != null) TextButton(onPressed: _remove, child: const Text('Remove this treat')),
          ],
        ),
      ),
    );
  }
}
