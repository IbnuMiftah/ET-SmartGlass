import 'package:flutter/material.dart';

/// Central theme for ET-SmartGlass.
/// Designed for accessibility: high contrast, large text, clear focus indicators.
class AppTheme {
  AppTheme._();

  // Brand colours
  static const Color primaryColor = Color(0xFF1565C0); // deep blue
  static const Color secondaryColor = Color(0xFF00897B); // teal
  static const Color errorColor = Color(0xFFD32F2F);
  static const Color backgroundDark = Color(0xFF121212);
  static const Color surfaceDark = Color(0xFF1E1E1E);
  static const Color onSurfaceDark = Color(0xFFE0E0E0);

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: const ColorScheme.dark(
        primary: primaryColor,
        secondary: secondaryColor,
        error: errorColor,
        surface: surfaceDark,
        onSurface: onSurfaceDark,
      ),
      scaffoldBackgroundColor: backgroundDark,

      // Large, readable text throughout
      textTheme: const TextTheme(
        displayLarge: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: onSurfaceDark),
        displayMedium: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: onSurfaceDark),
        headlineMedium: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: onSurfaceDark),
        titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: onSurfaceDark),
        bodyLarge: TextStyle(fontSize: 18, color: onSurfaceDark),
        bodyMedium: TextStyle(fontSize: 16, color: onSurfaceDark),
        labelLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: onSurfaceDark),
      ),

      // Large touch targets (minimum 48×48 dp per accessibility guidelines)
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(double.infinity, 64),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),

      appBarTheme: const AppBarTheme(
        backgroundColor: surfaceDark,
        foregroundColor: onSurfaceDark,
        titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: onSurfaceDark),
        elevation: 0,
      ),

      cardTheme: CardThemeData(
        color: surfaceDark,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      ),

      iconTheme: const IconThemeData(size: 32, color: onSurfaceDark),

      focusColor: primaryColor,
    );
  }
}
