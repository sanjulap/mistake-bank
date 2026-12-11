import 'package:flutter/material.dart';

import '../../core/utils/formatters.dart';

class ColorSwatchPicker extends StatelessWidget {
  const ColorSwatchPicker({super.key, required this.colors, required this.selected, required this.onSelected});

  final List<String> colors;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final hex in colors)
          Semantics(
            button: true,
            selected: hex.toUpperCase() == selected.toUpperCase(),
            label: 'Colour $hex',
            child: InkResponse(
              onTap: () => onSelected(hex),
              radius: 24,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colorFromHex(hex),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: hex.toUpperCase() == selected.toUpperCase()
                        ? Theme.of(context).colorScheme.onSurface
                        : Colors.transparent,
                    width: 3,
                  ),
                ),
                child: hex.toUpperCase() == selected.toUpperCase()
                    ? const Icon(Icons.check, color: Colors.white, size: 20)
                    : null,
              ),
            ),
          ),
      ],
    );
  }
}
