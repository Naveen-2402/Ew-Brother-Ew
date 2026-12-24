import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../domain/sky.dart';
import '../../../domain/tonight.dart';

/// Everything the user saw in the real sky, the newest first. A tap answers with the [Wanderer],
/// [Star] or [Constellation], to turn to it.
Future<Object?> showSeen(BuildContext context, Map<String, String> seen, StarMap map) {
  final things = [
    for (final MapEntry(:key, :value) in seen.entries.toList().reversed)
      if (skyThing(map, key) case final it?) (it, value),
  ];
  return showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.paddingOf(context).bottom),
        children: [
          Text('Seen for real', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          for (final (it, day) in things)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(switch (it) { Wanderer() => it.label, Star() => it.name, _ => (it as Constellation).name }),
              subtitle: Text(switch (it) {
                Wanderer.moon => 'Our moon',
                Wanderer() => 'Planet',
                Star() => 'Star',
                _ => 'Constellation, ${(it as Constellation).meaning}',
              }),
              trailing: Text(formatShortDate(day, withYear: true)),
              onTap: () => Navigator.of(context).pop(it),
            ),
        ],
      ),
    ),
  );
}
