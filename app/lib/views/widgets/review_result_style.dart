import 'package:flutter/material.dart';

import '../../data/models/enums.dart';

extension ReviewResultStyle on ReviewResult {
  IconData get icon => switch (this) {
        ReviewResult.got => Icons.check,
        ReviewResult.partly => Icons.adjust,
        ReviewResult.missed => Icons.close,
      };

  Color color(ColorScheme scheme) => switch (this) {
        ReviewResult.got => Colors.green.shade700,
        ReviewResult.partly => Colors.orange.shade700,
        ReviewResult.missed => scheme.error,
      };
}
