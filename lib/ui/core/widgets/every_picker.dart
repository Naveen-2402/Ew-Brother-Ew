import 'package:flutter/material.dart';

/// Minutes between interval reminders. 15 is the floor: Android may delay closer alarms anyway.
const everyChoices = [15, 30, 45, 60, 90, 120, 180];

/// Limits for a typed ("Custom") interval, in minutes.
const minEvery = 15;
const maxEvery = 720;

String everyLabel(int m) => m < 60 ? '$m min' : (m % 60 == 0 ? '${m ~/ 60} h' : '${m ~/ 60} h ${m % 60}');

/// "Every" choice for repeating reminders (habits and repeat-daily tasks): the usual gaps as
/// chips, plus "Custom" with a minutes box. [onChanged] gets the minutes, or null while a
/// typed value is out of range (the caller blocks saving then).
class EveryPicker extends StatefulWidget {
  const EveryPicker({super.key, required this.every, required this.onChanged});

  final int every;
  final ValueChanged<int?> onChanged;

  @override
  State<EveryPicker> createState() => _EveryPickerState();
}

class _EveryPickerState extends State<EveryPicker> {
  // A saved gap that isn't one of the chips opens as Custom with its value.
  late bool _custom = !everyChoices.contains(widget.every);
  late final _text = TextEditingController(text: '${widget.every}');

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  int? get _typed {
    final m = int.tryParse(_text.text.trim());
    return m != null && m >= minEvery && m <= maxEvery ? m : null;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Every', style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final m in everyChoices)
              ChoiceChip(
                label: Text(everyLabel(m)),
                selected: !_custom && widget.every == m,
                onSelected: (_) {
                  setState(() => _custom = false);
                  widget.onChanged(m);
                },
              ),
            ChoiceChip(
              label: const Text('Custom'),
              selected: _custom,
              onSelected: (_) {
                setState(() {
                  _custom = true;
                  _text.text = '${widget.every}';
                });
                widget.onChanged(_typed);
              },
            ),
          ],
        ),
        if (_custom) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _text,
            keyboardType: TextInputType.number,
            maxLength: 3,
            decoration: InputDecoration(
              counterText: '',
              prefixText: 'Every  ',
              suffixText: 'minutes',
              errorText: _typed == null ? '$minEvery to $maxEvery minutes' : null,
            ),
            onChanged: (_) {
              setState(() {});
              widget.onChanged(_typed);
            },
          ),
        ],
      ],
    );
  }
}
