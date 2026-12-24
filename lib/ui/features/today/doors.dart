import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../focus/scene_tools.dart';
import '../last/last_door.dart';
import '../letters/letters_door.dart';
import '../tonight/tonight_door.dart';

/// The small pictures under Focus that open pages of their own.
class TodayDoors extends StatelessWidget {
  const TodayDoors({super.key, required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final doors = [TonightDoor(now: now), const LastDoor(), const LettersDoor()];
    // Large text needs the whole width.
    final large = MediaQuery.textScalerOf(context).scale(10) > 12.5;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: large
          ? Column(
              children: [for (final (i, d) in doors.indexed) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 10), child: d)],
            )
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, d) in doors.indexed) ...[if (i > 0) const SizedBox(width: 10), Expanded(child: d)],
                ],
              ),
            ),
    );
  }
}

/// One door: a picture, its name and what is new behind it.
class Door extends StatelessWidget {
  const Door({
    super.key,
    required this.title,
    required this.line,
    this.news = false,
    required this.painter,
    required this.onTap,
  });

  final String title;
  final String line;

  /// [line] asks for a look.
  final bool news;
  final CustomPainter painter;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: CustomPaint(
          painter: painter,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 136),
                child: Align(
                  alignment: Alignment.bottomLeft,
                  heightFactor: 1,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(12, 26, 8, 11),
                    // Dark under the words, whatever the picture.
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x00120C1E), Color(0xCC120C1E), Color(0xF2120C1E)],
                        stops: [0, 0.5, 1],
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: skyText(15.5, 720, height: 1.2)),
                        Text(
                          line,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: skyText(12, 560, height: 1.25).copyWith(color: news ? EwColors.dark.warn : null),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
