import 'package:flutter/material.dart';

class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [
                  Color(0xFF0D1326),
                  Color(0xFF0B0F1A),
                  Color(0xFF0B1622),
                ]
              : const [
                  Color(0xFFF3F6FF),
                  Color(0xFFFAFBFF),
                  Color(0xFFF0FAFC),
                ],
        ),
      ),
      child: child,
    );
  }
}
