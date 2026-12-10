import 'package:flutter/material.dart';

class AppColors {
  static const Color teal = Color(0xFF0F8B7D);
  static const Color tealDark = Color(0xFF0A5E54);
  static const Color blue = Color(0xFF427EE0);
  static const Color blueDeep = Color(0xFF1F4E9E);
  static const Color cobalt = Color(0xFF2352C4);
  static const Color navy = Color(0xFF152238);
  static const Color lime = Color(0xFFDDF834);

  static const Color background = Color(0xFFF2F6F9);
  static const Color cardSurface = Colors.white;
  static const Color textPrimary = Color(0xFF111B2B);
  static const Color textSecondary = Color(0xFF5A6A7E);
  static const Color borderLight = Color(0xFFE1EAF2);

  static const LinearGradient brandGradient = LinearGradient(
    colors: [teal, blue],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

class AppTheme {
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.teal,
        primary: AppColors.teal,
        secondary: AppColors.blue,
        surface: AppColors.background,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.navy,
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
