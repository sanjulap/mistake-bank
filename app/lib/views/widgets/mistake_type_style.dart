import 'package:flutter/material.dart';

import '../../data/models/enums.dart';

extension MistakeTypeStyle on MistakeType {
  IconData get icon => switch (this) {
        MistakeType.careless => Icons.bolt,
        MistakeType.concept => Icons.lightbulb_outline,
        MistakeType.misread => Icons.menu_book_outlined,
        MistakeType.time => Icons.timer_outlined,
        MistakeType.formula => Icons.functions,
        MistakeType.other => Icons.more_horiz,
      };

  Color get color => switch (this) {
        MistakeType.careless => const Color(0xFFF57C00),
        MistakeType.concept => const Color(0xFF7B1FA2),
        MistakeType.misread => const Color(0xFF1976D2),
        MistakeType.time => const Color(0xFFD32F2F),
        MistakeType.formula => const Color(0xFF00897B),
        MistakeType.other => const Color(0xFF616161),
      };
}

class MistakeTypeChip extends StatelessWidget {
  const MistakeTypeChip({super.key, required this.type});

  final MistakeType type;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: type.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(type.icon, size: 14, color: type.color),
          const SizedBox(width: 4),
          Text(type.label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: type.color)),
        ],
      ),
    );
  }
}
