import 'package:flutter/material.dart';

class AppColors {
  static const Color teal = Color(0xFF3592FD);
  static const Color tealDark = Color(0xFF1D7AFC);
  static const Color blue = Color(0xFF3592FD);
  static const Color blueDeep = Color(0xFF2563EB);
  static const Color cobalt = Color(0xFF3592FD);
  static const Color navy = Color(0xFF14161F);
  static const Color lime = Color(0xFFDDF834);
  static const Color softIndigoBg = Color(0xFFF0F9FD);
  static const Color softMint = Color(0xFF10B981);

  static const Color background = Colors.white;
  static const Color cardSurface = Colors.white;
  static const Color surfaceSubtle = Color(0xFFF6F8FA);
  static const Color textPrimary = Color(0xFF14161F);
  static const Color textSecondary = Color(0xFF6E7585);
  static const Color borderLight = Color(0xFFEBEEF3);

  static const LinearGradient brandGradient = LinearGradient(
    colors: [Color(0xFF3592FD), Color(0xFF5CA8FF)],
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
