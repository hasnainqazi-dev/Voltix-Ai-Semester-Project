import 'package:flutter/material.dart';

/// WattWise colours: teal with amber accents on a light background.
class AppColors {
  static const teal = Color(0xFF0F5C63);
  static const tealLight = Color(0xFFD8EBEC);
  static const amber = Color(0xFFE3A21A);
  static const amberLight = Color(0xFFFBF0D6);
  static const background = Color(0xFFF5F7F7);
  static const text = Color(0xFF1B2B2D);
  static const muted = Color(0xFF5B6B6D);
  static const danger = Color(0xFFB3261E);
  static const dangerLight = Color(0xFFF9DEDC);
  static const success = Color(0xFF2E7D4F);

  /// Colours for chart slices and bars (teal and amber first).
  static const chart = [
    teal,
    amber,
    Color(0xFF3E8E95),
    Color(0xFFB5761B),
    Color(0xFF7FB8BC),
    Color(0xFF8C5A3C),
    Color(0xFF5A6E9A),
    Color(0xFF9AA5A6),
  ];
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.teal,
    primary: AppColors.teal,
    secondary: AppColors.amber,
    surface: Colors.white,
    error: AppColors.danger,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.background,
    textTheme: base.textTheme.apply(bodyColor: AppColors.text, displayColor: AppColors.text),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.teal,
      foregroundColor: Colors.white,
      elevation: 0,
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE1E7E7)),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder(), filled: true, fillColor: Colors.white),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(backgroundColor: AppColors.teal, minimumSize: const Size(0, 48)),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: AppColors.amberLight,
    ),
    navigationRailTheme: const NavigationRailThemeData(
      backgroundColor: Colors.white,
      indicatorColor: AppColors.amberLight,
      selectedIconTheme: IconThemeData(color: AppColors.teal),
      selectedLabelTextStyle: TextStyle(color: AppColors.teal, fontWeight: FontWeight.w600),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
