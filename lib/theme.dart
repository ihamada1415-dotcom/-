import 'package:material_ui/material_ui.dart';

class AppColors {
  static const wood = Color(0xFF6B4226);
  static const woodDark = Color(0xFF4A2C18);
  static const woodLight = Color(0xFF8E5C36);
  static const wall = Color(0xFF2F3A4A);
  static const wallDark = Color(0xFF242D3A);
  static const floor = Color(0xFF5B4636);
  static const floorDark = Color(0xFF4C3A2C);
  static const lamp = Color(0xFFFFD98A);
  static const cream = Color(0xFFF5EBD0);
  static const fire = Color(0xFFE0533D);
  static const success = Color(0xFF5DBB63);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.woodLight,
    brightness: Brightness.dark,
    surface: const Color(0xFF1E2530),
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: const Color(0xFF1A2029),
    fontFamily: null,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.lamp,
        foregroundColor: AppColors.woodDark,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.cream,
        minimumSize: const Size.fromHeight(52),
        side: const BorderSide(color: AppColors.woodLight, width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
  );
}
