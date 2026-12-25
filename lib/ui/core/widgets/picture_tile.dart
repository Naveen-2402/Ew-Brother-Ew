import 'package:flutter/material.dart';

import '../theme.dart';

/// One of a row of small pictures to choose from: a habit's plant, an alert's picture.
/// No [picture]: "one at random".
class PictureTile extends StatelessWidget {
  const PictureTile({
    super.key,
    required this.label,
    required this.says,
    required this.on,
    required this.onTap,
    this.picture,
  });

  final String label;

  /// For TalkBack.
  final String says;
  final bool on;
  final VoidCallback onTap;
  final Widget? picture;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Semantics(
      button: true,
      selected: on,
      label: says,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          decoration: BoxDecoration(
            color: c.surfaceHigh,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: on ? c.good : Colors.transparent, width: 2),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 60,
                width: double.infinity,
                child: picture ?? Icon(Icons.shuffle_rounded, size: 28, color: on ? c.good : c.muted),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, style: ewText(12.5, on ? 680 : 540, color: c.text)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
