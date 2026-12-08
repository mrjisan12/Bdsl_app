import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class BdslColors extends ThemeExtension<BdslColors> {
  const BdslColors({
    required this.cyan,
    required this.emerald,
    required this.glass,
    required this.softShadow,
  });

  final Color cyan;
  final Color emerald;
  final Color glass;
  final Color softShadow;

  @override
  BdslColors copyWith({
    Color? cyan,
    Color? emerald,
    Color? glass,
    Color? softShadow,
  }) {
    return BdslColors(
      cyan: cyan ?? this.cyan,
      emerald: emerald ?? this.emerald,
      glass: glass ?? this.glass,
      softShadow: softShadow ?? this.softShadow,
    );
  }

  @override
  BdslColors lerp(ThemeExtension<BdslColors>? other, double t) {
    if (other is! BdslColors) return this;
    return BdslColors(
      cyan: Color.lerp(cyan, other.cyan, t)!,
      emerald: Color.lerp(emerald, other.emerald, t)!,
      glass: Color.lerp(glass, other.glass, t)!,
      softShadow: Color.lerp(softShadow, other.softShadow, t)!,
    );
  }
}

class BdslTheme {
  static const _primary = Color(0xFF4F46E5);
  static const _cyan = Color(0xFF0891B2);
  static const _emerald = Color(0xFF059669);

  static ThemeData light() => _theme(
        ColorScheme.fromSeed(
          seedColor: _primary,
          brightness: Brightness.light,
          primary: _primary,
          secondary: _cyan,
          tertiary: _emerald,
          surface: const Color(0xFFF8FAFC),
          surfaceContainerLow: const Color(0xFFFFFFFF),
          surfaceContainerHighest: const Color(0xFFEEF2F7),
          error: const Color(0xFFDC2626),
        ),
        const BdslColors(
          cyan: _cyan,
          emerald: _emerald,
          glass: Color(0xFAFFFFFF),
          softShadow: Color(0x120F172A),
        ),
        SystemUiOverlayStyle.dark,
      );

  static ThemeData dark() => _theme(
        ColorScheme.fromSeed(
          seedColor: _primary,
          brightness: Brightness.dark,
          primary: const Color(0xFF818CF8),
          secondary: const Color(0xFF22D3EE),
          tertiary: const Color(0xFF34D399),
          surface: const Color(0xFF0B0F1A),
          surfaceContainerLow: const Color(0xFF13192B),
          surfaceContainerHighest: const Color(0xFF1E263D),
          error: const Color(0xFFF87171),
        ),
        const BdslColors(
          cyan: Color(0xFF22D3EE),
          emerald: Color(0xFF34D399),
          glass: Color(0xF0141B2D),
          softShadow: Color(0x55000000),
        ),
        SystemUiOverlayStyle.light,
      );

  static ThemeData _theme(
    ColorScheme scheme,
    BdslColors extension,
    SystemUiOverlayStyle overlayStyle,
  ) {
    final base = ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      fontFamily: 'Noto Sans Bengali',
    );
    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      extensions: [extension],
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        systemOverlayStyle: overlayStyle,
        titleTextStyle: base.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          color: scheme.onSurface,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        elevation: 0,
        height: 72,
        backgroundColor: scheme.surfaceContainerLow,
        indicatorColor: scheme.primary,
        labelTextStyle: WidgetStateProperty.all(
          base.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      textTheme: base.textTheme.copyWith(
        displayLarge: base.textTheme.displayLarge?.copyWith(
          fontWeight: FontWeight.w900,
          letterSpacing: 0,
        ),
        headlineMedium: base.textTheme.headlineMedium?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: 0,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: 0,
        ),
        bodyLarge: base.textTheme.bodyLarge?.copyWith(height: 1.45),
      ),
    );
  }
}
