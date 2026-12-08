import 'package:flutter/material.dart';

class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.surface,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.alphaBlend(
                scheme.primaryContainer.withValues(alpha: .28),
                scheme.surface,
              ),
              scheme.surface,
              Color.alphaBlend(
                scheme.secondaryContainer.withValues(alpha: .22),
                scheme.surface,
              ),
            ],
          ),
        ),
        child: child,
      ),
    );
  }
}
