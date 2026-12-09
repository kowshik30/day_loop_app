import 'package:flutter/material.dart';

class DayLoopTheme {
  static const green = Color(0xFF16805D),
      navy = Color(0xFF182C3B),
      gold = Color(0xFFE8B44C),
      ivory = Color(0xFFF8F7F2);
  static ThemeData create(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme =
        ColorScheme.fromSeed(seedColor: green, brightness: brightness).copyWith(
          primary: dark ? const Color(0xFF60C99A) : green,
          secondary: dark ? const Color(0xFFF2C66D) : navy,
          onSurface: dark ? const Color(0xFFF0F5F2) : navy,
          onSurfaceVariant: dark
              ? const Color(0xFFA5B6AE)
              : const Color(0xFF65756D),
          surfaceContainerHigh: dark
              ? const Color(0xFF22343E)
              : const Color(0xFFE4F2E9),
          error: dark ? const Color(0xFFE59A89) : const Color(0xFFC56B5C),
          surface: dark ? const Color(0xFF1A2932) : Colors.white,
          outlineVariant: dark
              ? const Color(0xFF30434D)
              : const Color(0xFFE2E8E3),
        );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: 'Lato',
      scaffoldBackgroundColor: dark ? const Color(0xFF101B21) : ivory,
      appBarTheme: AppBarTheme(
        backgroundColor: dark ? const Color(0xFF101B21) : ivory,
        foregroundColor: scheme.onSurface,
        centerTitle: false,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        margin: const EdgeInsets.symmetric(vertical: 6),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        contentPadding: const EdgeInsets.all(16),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: dark
            ? const Color(0xFF22343E)
            : const Color(0xFFE4F2E9),
      ),
    );
  }
}
