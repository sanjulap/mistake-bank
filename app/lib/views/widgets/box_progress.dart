import 'package:flutter/material.dart';

import '../../core/constants/srs.dart';

/// Shows a mistake's Leitner box as a row of segments, one per box.
class BoxProgress extends StatelessWidget {
  const BoxProgress({super.key, required this.box, this.mastered = false, this.height = 6, this.showLabel = false});

  final int box;
  final bool mastered;
  final double height;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final filled = mastered ? Srs.maxBox + 1 : box + 1;
    final activeColor = mastered ? Colors.green.shade600 : scheme.primary;

    final bar = Row(
      children: [
        for (var i = 0; i <= Srs.maxBox; i++) ...[
          if (i > 0) const SizedBox(width: 3),
          Expanded(
            child: Container(
              height: height,
              decoration: BoxDecoration(
                color: i < filled ? activeColor : scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(height),
              ),
            ),
          ),
        ],
      ],
    );

    return Semantics(
      label: mastered ? 'Mastered' : 'Box ${box + 1} of ${Srs.maxBox + 1}',
      excludeSemantics: true,
      child: showLabel
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bar,
                const SizedBox(height: 4),
                Text(
                  mastered ? 'Mastered' : 'Box ${box + 1} of ${Srs.maxBox + 1}',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            )
          : bar,
    );
  }
}
