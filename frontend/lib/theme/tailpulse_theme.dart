import 'package:flutter/material.dart';

/// Strict Black, White & Touch of Green design tokens.
/// Audited against WCAG 2.1 AA/AAA and Apple HIG (dark-mode.md, color.md, typography.md).
class TailPulseColors extends ThemeExtension<TailPulseColors> {
  const TailPulseColors({
    required this.canvas,
    required this.card,
    required this.subtle,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.signalGreen,
    required this.onSignalGreen,
    required this.signalGreenTint,
    required this.downFill,
    required this.onDownFill,
  });

  final Color canvas;
  final Color card;
  final Color subtle;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color signalGreen;
  final Color onSignalGreen;
  final Color signalGreenTint;
  final Color downFill;
  final Color onDownFill;

  /// Dark Mode tokens:
  /// - #F5F5F7 on #121212 => 17.21:1
  /// - #A3A3A3 on #121212 => 7.43:1
  /// - #8E8E93 on #121212 => 5.75:1
  /// - #16C784 on #121212 => 8.51:1
  /// - #000000 on #16C784 => 9.54:1
  static const dark = TailPulseColors(
    canvas: Color(0xFF000000),
    card: Color(0xFF121212),
    subtle: Color(0xFF1C1C1E),
    border: Color(0xFF262626),
    textPrimary: Color(0xFFF5F5F7),
    textSecondary: Color(0xFFA3A3A3),
    textTertiary: Color(0xFF8E8E93),
    signalGreen: Color(0xFF16C784),
    onSignalGreen: Color(0xFF000000),
    signalGreenTint: Color(0x1F16C784),
    downFill: Color(0xFFF5F5F7),
    onDownFill: Color(0xFF000000),
  );

  /// Light Mode tokens:
  /// - #0B0B0B on #FFFFFF => 19.68:1
  /// - #525252 on #F5F5F5 => 7.17:1
  /// - #595959 on #F5F5F5 => 6.30:1
  /// - #0A7B50 on #FFFFFF => 5.30:1
  /// - #FFFFFF on #0A7B50 => 5.30:1
  static const light = TailPulseColors(
    canvas: Color(0xFFFFFFFF),
    card: Color(0xFFF5F5F5),
    subtle: Color(0xFFEBEBEB),
    border: Color(0xFFE5E5E5),
    textPrimary: Color(0xFF0B0B0B),
    textSecondary: Color(0xFF525252),
    textTertiary: Color(0xFF595959),
    signalGreen: Color(0xFF0A7B50),
    onSignalGreen: Color(0xFFFFFFFF),
    signalGreenTint: Color(0x1A0A7B50),
    downFill: Color(0xFF0B0B0B),
    onDownFill: Color(0xFFFFFFFF),
  );

  @override
  TailPulseColors copyWith({
    Color? canvas,
    Color? card,
    Color? subtle,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? signalGreen,
    Color? onSignalGreen,
    Color? signalGreenTint,
    Color? downFill,
    Color? onDownFill,
  }) {
    return TailPulseColors(
      canvas: canvas ?? this.canvas,
      card: card ?? this.card,
      subtle: subtle ?? this.subtle,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      signalGreen: signalGreen ?? this.signalGreen,
      onSignalGreen: onSignalGreen ?? this.onSignalGreen,
      signalGreenTint: signalGreenTint ?? this.signalGreenTint,
      downFill: downFill ?? this.downFill,
      onDownFill: onDownFill ?? this.onDownFill,
    );
  }

  @override
  TailPulseColors lerp(ThemeExtension<TailPulseColors>? other, double t) {
    if (other is! TailPulseColors) return this;
    return TailPulseColors(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      card: Color.lerp(card, other.card, t)!,
      subtle: Color.lerp(subtle, other.subtle, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textTertiary: Color.lerp(textTertiary, other.textTertiary, t)!,
      signalGreen: Color.lerp(signalGreen, other.signalGreen, t)!,
      onSignalGreen: Color.lerp(onSignalGreen, other.onSignalGreen, t)!,
      signalGreenTint: Color.lerp(signalGreenTint, other.signalGreenTint, t)!,
      downFill: Color.lerp(downFill, other.downFill, t)!,
      onDownFill: Color.lerp(onDownFill, other.onDownFill, t)!,
    );
  }
}

extension TailPulseThemeContext on BuildContext {
  TailPulseColors get tp => Theme.of(this).extension<TailPulseColors>()!;
}

class TailPulseTheme {
  static const List<FontFeature> tabularFigures = [
    FontFeature.tabularFigures(),
  ];

  static TextStyle mono({
    required double fontSize,
    FontWeight fontWeight = FontWeight.w500,
    Color? color,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: const ['SF Mono', 'JetBrains Mono', 'Menlo', 'Roboto Mono'],
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      fontFeatures: tabularFigures,
    );
  }

  static ThemeData build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final c = isDark ? TailPulseColors.dark : TailPulseColors.light;

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: c.signalGreen,
      onPrimary: c.onSignalGreen,
      secondary: c.textPrimary,
      onSecondary: c.canvas,
      error: c.textPrimary,
      onError: c.canvas,
      surface: c.canvas,
      onSurface: c.textPrimary,
      outline: c.border,
      surfaceContainerHighest: c.card,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: c.canvas,
      extensions: [c],
      dividerColor: c.border,
      appBarTheme: AppBarTheme(
        backgroundColor: c.canvas,
        foregroundColor: c.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: c.textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.canvas,
        indicatorColor: c.subtle,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? c.textPrimary : c.textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: selected ? c.textPrimary : c.textSecondary,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: c.canvas,
        indicatorColor: c.subtle,
        selectedIconTheme: IconThemeData(color: c.textPrimary, size: 22),
        unselectedIconTheme: IconThemeData(color: c.textSecondary, size: 22),
        selectedLabelTextStyle: TextStyle(
          color: c.textPrimary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelTextStyle: TextStyle(
          color: c.textSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
      textTheme: TextTheme(
        headlineMedium: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: c.textPrimary,
          letterSpacing: -0.4,
        ),
        titleMedium: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: c.textPrimary,
        ),
        bodyLarge: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w400,
          color: c.textPrimary,
          height: 1.35,
        ),
        bodyMedium: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w400,
          color: c.textSecondary,
          height: 1.35,
        ),
        labelLarge: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: c.textPrimary,
        ),
        bodySmall: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w400,
          color: c.textTertiary,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.canvas,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: c.border,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          side: BorderSide(color: c.border),
        ),
      ),
    );
  }
}
