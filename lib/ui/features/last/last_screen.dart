import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/last_repository.dart';
import '../../../domain/last_time.dart';
import '../../../domain/models.dart' show LastLook;
import '../../app_controller.dart';
import '../../core/theme.dart';
import '../../core/widgets/page_parts.dart';
import '../focus/scene_tools.dart';
import '../play/game_scene.dart';
import 'last_scene.dart';
import 'thing_screen.dart';
import 'thing_sheet.dart';

void openLast(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LastScreen()));

/// "When did I last...?": things done now and then and things that run out, each a jar of
/// fireflies (or an hourglass) that says at a glance how long ago it was. A tap opens one.
class LastScreen extends StatelessWidget {
  const LastScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final (today, look) = context.select<AppController, (String, LastLook)>((a) => (a.today, a.settings.lastLook));
    return NightTheme(
      child: FromData<List<LastThing>>(
        load: context.read<LastRepository>().all,
        builder: (context, things) => _Things(things: things == null ? null : inOrder(things, today), today: today, look: look),
      ),
    );
  }
}

class _Things extends StatefulWidget {
  const _Things({required this.things, required this.today, required this.look});

  /// null: not read yet.
  final List<LastThing>? things;
  final String today;
  final LastLook look;

  @override
  State<_Things> createState() => _ThingsState();
}

class _ThingsState extends State<_Things> with GameLoop<_Things> {
  @override
  bool step(double dt) => false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TickerMode.valuesOf(context).enabled) {
      wake();
    } else {
      rest();
    }
  }

  @override
  void didUpdateWidget(_Things old) {
    super.didUpdateWidget(old);
    if (TickerMode.valuesOf(context).enabled) wake();
  }

  Widget _cell(LastThing t) {
    final waits = t.waiting(widget.today);
    final fresh = t.fresh(widget.today);
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openThing(context, t.id),
        child: Column(
          children: [
            SizedBox(
              height: thingTall,
              width: double.infinity,
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: ThingPainter(
                    look: widget.look,
                    fresh: () => fresh,
                    waiting: waits,
                    seed: t.id,
                    time: () => time,
                    repaint: frame,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 22),
              child: Column(
                children: [
                  Text(t.name, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: skyText(15, 640, height: 1.2)),
                  const SizedBox(height: 2),
                  Text(
                    t.when(widget.today),
                    textAlign: TextAlign.center,
                    style: skyText(13.5, 600, height: 1.3).copyWith(color: waits ? EwColors.dark.warn : pageLavender),
                  ),
                  Text(
                    t.rhythm,
                    textAlign: TextAlign.center,
                    style: skyText(12, 480, height: 1.3).copyWith(color: const Color(0xFFC2B8CE)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final things = widget.things ?? const <LastThing>[];
    final waiting = things.where((t) => t.waiting(widget.today)).length;
    final pad = MediaQuery.paddingOf(context);
    final jars = widget.look == LastLook.jars;
    final hint = things.isEmpty
        ? 'A haircut, the scooter service, the passport: put in one thing and the day you last did it. It gets ${jars ? 'a jar of fireflies' : 'an hourglass'}.'
        : jars
            ? 'Fresh jars shine. Old ones go dark. Tap one to fill it again.'
            : 'Sand on top is the time left. Tap one to turn it over.';
    return Scaffold(
      backgroundColor: const Color(0xFF14183A),
      body: Stack(
        fit: StackFit.expand,
        children: [
          StillPicture(painter: LastBackPainter(widget.look), id: widget.look, color: const Color(0xFF14183A)),
          NotificationListener<ScrollStartNotification>(
            onNotification: (_) {
              wake();
              return false;
            },
            child: ListView(
              padding: EdgeInsets.only(top: pad.top, bottom: pad.bottom + 24),
              children: [
                PageHead(
                  title: 'Last time',
                  line: switch (things.length) {
                    0 => 'When did I last...?',
                    final n => '$n ${n == 1 ? 'thing' : 'things'}, ${waiting == 0 ? 'none waiting' : '$waiting waiting'}',
                  },
                  button: 'New',
                  onButton: () => editThing(context, null),
                ),
                const SizedBox(height: 14),
                for (var i = 0; i < things.length; i += 2)
                  CustomPaint(
                    painter: RowPainter(look: widget.look, row: i ~/ 2),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(width: 8),
                        Expanded(child: _cell(things[i])),
                        Expanded(child: i + 1 < things.length ? _cell(things[i + 1]) : const SizedBox()),
                        const SizedBox(width: 8),
                      ],
                    ),
                  ),
                if (widget.things != null)
                  Padding(
                    padding: EdgeInsets.fromLTRB(28, things.isEmpty ? 90 : 6, 28, 0),
                    child: Text(hint, textAlign: TextAlign.center, style: skyText(things.isEmpty ? 15.5 : 13, 520, height: 1.4)),
                  ),
                if (widget.things != null && things.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(60, 18, 60, 0),
                    child: FilledButton(onPressed: () => editThing(context, null), child: const Text('Put in the first one')),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
