import 'package:flutter/material.dart';

import '../focus/scene_tools.dart';
import '../tonight/tonight_door.dart';

/// The small pictures under Focus that open pages of their own.
class TodayDoors extends StatelessWidget {
  const TodayDoors({super.key, required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Row(children: [Expanded(child: TonightDoor(now: now))]),
      );
}

/// One door: a picture, its name and what is new behind it.
class Door extends StatelessWidget {
  const Door({super.key, required this.title, required this.line, required this.painter, required this.onTap});

  final String title;
  final String line;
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
                constraints: const BoxConstraints(minHeight: 112),
                child: Align(
                  alignment: Alignment.bottomLeft,
                  heightFactor: 1,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: skyText(18, 720, height: 1.2)),
                        Text(line, maxLines: 2, overflow: TextOverflow.ellipsis, style: skyText(13, 540, height: 1.3)),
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
