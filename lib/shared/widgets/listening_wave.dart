import 'dart:math' as math;

import 'package:flutter/material.dart';

class ListeningWave extends StatefulWidget {
  const ListeningWave({super.key, required this.active, this.color});

  final bool active;
  final Color? color;

  @override
  State<ListeningWave> createState() => _ListeningWaveState();
}

class _ListeningWaveState extends State<ListeningWave>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.active) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant ListeningWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active != oldWidget.active) {
      if (widget.active) {
        _controller.repeat();
      } else {
        _controller.stop();
        _controller.value = 0;
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tint = widget.color ??
        (widget.active ? scheme.error : scheme.onSurfaceVariant);

    // Fixed height prevents surrounding widgets from shifting vertically while animating.
    return SizedBox(
      height: 44,
      child: Center(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(7, (index) {
                final t = (_controller.value * 2 * math.pi) + index * .75;
                final wave = (math.sin(t) + 1) / 2;
                final height = widget.active ? 10.0 + wave * 28.0 : 8.0;
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 3.5),
                  width: 6,
                  height: height,
                  decoration: BoxDecoration(
                    color: tint.withValues(
                      alpha: widget.active ? .45 + wave * .55 : .28,
                    ),
                    borderRadius: BorderRadius.circular(99),
                  ),
                );
              }),
            );
          },
        ),
      ),
    );
  }
}
