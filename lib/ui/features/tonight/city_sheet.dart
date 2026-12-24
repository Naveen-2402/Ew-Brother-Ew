import 'package:flutter/material.dart';

import '../../../domain/cities.dart';

/// Pick the city to look at the sky from; no city in the answer means the phone's own place.
/// null when closed without a choice.
Future<({City? city})?> pickCity(BuildContext context, String current) => showModalBottomSheet<({City? city})>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _CitySheet(current: current),
    );

class _CitySheet extends StatefulWidget {
  const _CitySheet({required this.current});

  /// The picked city, or empty with the phone's own place.
  final String current;

  @override
  State<_CitySheet> createState() => _CitySheetState();
}

class _CitySheetState extends State<_CitySheet> {
  String _text = '';

  @override
  Widget build(BuildContext context) {
    final found = findCities(_text);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.my_location_rounded),
              title: const Text('Use my location'),
              subtitle: const Text('Approximate, and it stays on this phone'),
              onTap: () => Navigator.of(context).pop((city: null)),
            ),
            const SizedBox(height: 4),
            TextField(
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(hintText: 'Your city, or a big one near it', prefixIcon: Icon(Icons.search_rounded)),
              onChanged: (t) => setState(() => _text = t),
              onSubmitted: (_) {
                if (found.isNotEmpty) Navigator.of(context).pop((city: found.first));
              },
            ),
            const SizedBox(height: 8),
            Expanded(
              child: found.isEmpty
                  ? const Center(child: Text('Not in the list. Pick the nearest big city.'))
                  : ListView.builder(
                      itemCount: found.length,
                      itemBuilder: (context, i) {
                        final c = found[i];
                        return ListTile(
                          title: Text(c.name),
                          subtitle: Text(c.country),
                          trailing: c.name == widget.current ? const Icon(Icons.check_rounded) : null,
                          onTap: () => Navigator.of(context).pop((city: c)),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
