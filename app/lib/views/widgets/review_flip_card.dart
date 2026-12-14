import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A card that turns over in 3D between [front] and [back] when [isFlipped]
/// changes. Give each card its own key so a new card starts face up instead
/// of turning back.
class ReviewFlipCard extends StatefulWidget {
  const ReviewFlipCard({
    super.key,
    required this.front,
    required this.back,
    required this.isFlipped,
    this.onTap,
    this.duration = const Duration(milliseconds: 450),
  });

  final Widget front;
  final Widget back;
  final bool isFlipped;
  final VoidCallback? onTap;
  final Duration duration;

  @override
  State<ReviewFlipCard> createState() => _ReviewFlipCardState();
}

class _ReviewFlipCardState extends State<ReviewFlipCard> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: widget.isFlipped ? 1 : 0,
  );
  late final Animation<double> _turn = CurvedAnimation(parent: _controller, curve: Curves.easeInOutCubic);

  @override
  void didUpdateWidget(ReviewFlipCard old) {
    super.didUpdateWidget(old);
    _controller.duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : widget.duration;
    if (widget.isFlipped != old.isFlipped) {
      widget.isFlipped ? _controller.forward() : _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _turn,
        builder: (context, _) {
          final angle = _turn.value * math.pi;
          final showBack = angle > math.pi / 2;
          // setEntry(3, 2, ...) adds perspective, so the near edge looks bigger while turning.
          final transform = Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..rotateY(angle);
          return Transform(
            alignment: Alignment.center,
            transform: transform,
            child: showBack
                // The back is turned a further half turn so its content is not mirrored.
                ? Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.rotationY(math.pi),
                    child: _Face(child: widget.back),
                  )
                : _Face(child: widget.front),
          );
        },
      ),
    );
  }
}

class _Face extends StatelessWidget {
  const _Face({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      clipBehavior: Clip.antiAlias,
      child: SizedBox.expand(child: child),
    );
  }
}
