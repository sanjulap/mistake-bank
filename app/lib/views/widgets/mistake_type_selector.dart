import 'package:flutter/material.dart';

import '../../data/models/enums.dart';
import 'mistake_type_style.dart';

/// Form field for choosing why a mistake happened. Shows every type as a
/// selectable tile with its icon and a short description, and takes part in
/// Form validation like a normal text field.
class MistakeTypeSelector extends FormField<MistakeType> {
  MistakeTypeSelector({
    super.key,
    super.initialValue,
    ValueChanged<MistakeType>? onChanged,
    super.validator,
    super.enabled,
  }) : super(
         builder: (field) {
           final theme = Theme.of(field.context);
           return Column(
             crossAxisAlignment: CrossAxisAlignment.start,
             children: [
               LayoutBuilder(
                 builder: (context, constraints) {
                   const spacing = 8.0;
                   final columns = constraints.maxWidth > 520 ? 3 : 2;
                   const types = MistakeType.values;
                   Widget tile(MistakeType type) => _TypeTile(
                     type: type,
                     selected: field.value == type,
                     hasError: field.hasError,
                     onTap: field.widget.enabled
                         ? () {
                             field.didChange(type);
                             onChanged?.call(type);
                           }
                         : null,
                   );
                   // Rows instead of a Wrap, so the tiles in a row stretch to the tallest one.
                   return Column(
                     children: [
                       for (var start = 0; start < types.length; start += columns)
                         Padding(
                           padding: EdgeInsets.only(top: start == 0 ? 0 : spacing),
                           child: IntrinsicHeight(
                             child: Row(
                               crossAxisAlignment: CrossAxisAlignment.stretch,
                               children: [
                                 for (var i = start; i < start + columns; i++) ...[
                                   if (i > start) const SizedBox(width: spacing),
                                   Expanded(child: i < types.length ? tile(types[i]) : const SizedBox()),
                                 ],
                               ],
                             ),
                           ),
                         ),
                     ],
                   );
                 },
               ),
               if (field.hasError)
                 Padding(
                   padding: const EdgeInsets.only(left: 12, top: 6),
                   child: Text(
                     field.errorText!,
                     style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                   ),
                 ),
             ],
           );
         },
       );
}

class _TypeTile extends StatelessWidget {
  const _TypeTile({required this.type, required this.selected, required this.hasError, this.onTap});

  final MistakeType type;
  final bool selected;
  final bool hasError;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final borderColor = selected
        ? type.color
        : hasError
        ? scheme.error
        : scheme.outlineVariant;

    return Semantics(
      button: true,
      selected: selected,
      label: '${type.label}: ${type.description}',
      child: Material(
        color: selected ? type.color.withValues(alpha: 0.12) : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: borderColor, width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Icon(type.icon, color: type.color),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(type.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(
                        type.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
