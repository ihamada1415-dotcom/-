import 'package:material_ui/material_ui.dart';

/// ألوان التطبيق: ليل دافئ، ضوء لمبات عنبري.
class AppColors {
  static const bg = Color(0xFF120E0C);
  static const surface = Color(0xFF1C1613);
  static const surfaceHigh = Color(0xFF261E19);
  static const outline = Color(0x1AFFF0DC);

  static const text = Color(0xFFF6EEE4);
  static const textSecondary = Color(0xFFC2B5A7);
  static const textTertiary = Color(0xFF8E8175);

  static const amber = Color(0xFFF2B35E);
  static const amberLight = Color(0xFFF8CD86);
  static const amberDeep = Color(0xFFE39A3F);
  static const onAmber = Color(0xFF2B1A0B);

  /// لون أعمدة الرسم البياني: مفحوص بـ validate_palette (dark, surface #1E1916).
  static const chart = Color(0xFFD28E05);

  static const success = Color(0xFF5BC48A);
  static const fire = Color(0xFFFF6A4D);
  static const fireDeep = Color(0xFFD9412E);
}

class AppRadius {
  static const card = 24.0;
  static const button = 18.0;
  static const chip = 14.0;
}

const appFont = 'IBMPlexSansArabic';

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.amber,
    brightness: Brightness.dark,
  ).copyWith(
    primary: AppColors.amber,
    onPrimary: AppColors.onAmber,
    surface: AppColors.surface,
    onSurface: AppColors.text,
    error: AppColors.fire,
  );

  const text = TextTheme(
    displaySmall: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, height: 1.25, color: AppColors.text),
    headlineSmall: TextStyle(fontSize: 23, fontWeight: FontWeight.w700, height: 1.3, color: AppColors.text),
    titleLarge: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: AppColors.text),
    titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.text),
    bodyLarge: TextStyle(fontSize: 15.5, height: 1.55, color: AppColors.text),
    bodyMedium: TextStyle(fontSize: 14, height: 1.5, color: AppColors.textSecondary),
    bodySmall: TextStyle(fontSize: 12.5, height: 1.45, color: AppColors.textTertiary),
    labelLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: appFont,
    fontFamilyFallback: const ['NotoColorEmoji'],
    scaffoldBackgroundColor: AppColors.bg,
    textTheme: text,
    splashFactory: InkRipple.splashFactory,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(
          fontFamily: appFont, fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.text),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.surfaceHigh,
      contentTextStyle: const TextStyle(fontFamily: appFont, color: AppColors.text, fontSize: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surfaceHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.card)),
      titleTextStyle: const TextStyle(
          fontFamily: appFont, fontSize: 19, fontWeight: FontWeight.w700, color: AppColors.text),
      contentTextStyle: const TextStyle(
          fontFamily: appFont, fontSize: 15, height: 1.55, color: AppColors.textSecondary),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.05),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      hintStyle: const TextStyle(color: AppColors.textTertiary),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.button),
        borderSide: const BorderSide(color: AppColors.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.button),
        borderSide: const BorderSide(color: AppColors.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.button),
        borderSide: const BorderSide(color: AppColors.amber, width: 1.6),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.amber,
        textStyle: const TextStyle(fontFamily: appFont, fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
    }),
  );
}
