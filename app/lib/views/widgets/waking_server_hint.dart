import 'package:flutter/material.dart';

/// Shown under the login and register buttons when the server is slow to
/// answer, which usually means the hosted API is starting up after being idle.
class WakingServerHint extends StatelessWidget {
  const WakingServerHint({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          Icon(Icons.hourglass_top, size: 18, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'The server is waking up. This can take up to a minute the first time.',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
