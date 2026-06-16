// lib/theme/app_theme.dart
import 'package:flutter/material.dart';

class AppColors {
  static const primary = Color(0xFF5C8A4A);
  static const primaryDark = Color(0xFF3D6B2E);
  static const primaryLight = Color(0xFF7AAD63);
  static const surface = Color(0xFFFCFCFB);
  static const surfaceSecondary = Color(0xFFF2F2F0);
  static const surfaceTertiary = Color(0xFFEAEAEA);
  static const onSurface = Color(0xFF111111);
  static const onSurfaceSecondary = Color(0xFF555555);
  static const error = Color(0xFFB3261E);
  static const megaGreen = Color(0xFF5C8A4A);
  static const googleBlue = Color(0xFF4285F4);
  static const cardBg = Color(0xFFF5F5F3);
}

ThemeData buildTheme({bool dark = false}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: AppColors.primary,
    surface: dark ? const Color(0xFF121212) : AppColors.surface,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? const Color(0xFF121212) : AppColors.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? const Color(0xFF1E1E1C) : AppColors.surface,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: dark ? Colors.white : AppColors.onSurface,
        fontSize: 20,
        fontWeight: FontWeight.bold,
      ),
      iconTheme: IconThemeData(color: dark ? Colors.white : AppColors.onSurface),
    ),
    cardTheme: CardTheme(
      color: dark ? const Color(0xFF1E1E1C) : AppColors.cardBg,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(double.infinity, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        elevation: 0,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF2A2A28) : AppColors.surfaceSecondary,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      backgroundColor: dark ? const Color(0xFF1E1E1C) : AppColors.surface,
      selectedItemColor: AppColors.primary,
      unselectedItemColor: AppColors.onSurfaceSecondary,
      type: BottomNavigationBarType.fixed,
      elevation: 0,
    ),
  );
}
