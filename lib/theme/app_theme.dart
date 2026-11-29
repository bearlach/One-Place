import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppThemeId {
  original,
  sageGarden,
  warmLatte,
  oceanBreeze,
  lavenderDream,
  peachBlossom,
  monochrome,
}

extension AppThemeIdX on AppThemeId {
  String get storageId => name;

  String get label {
    switch (this) {
      case AppThemeId.original:
        return 'Original OnePlace';
      case AppThemeId.sageGarden:
        return 'Sage Garden';
      case AppThemeId.warmLatte:
        return 'Warm Latte';
      case AppThemeId.oceanBreeze:
        return 'Ocean Breeze';
      case AppThemeId.lavenderDream:
        return 'Lavender Dream';
      case AppThemeId.peachBlossom:
        return 'Peach Blossom';
      case AppThemeId.monochrome:
        return 'Minimal Monochrome';
    }
  }

  AppPalette get palette {
    switch (this) {
      case AppThemeId.original:
        return const AppPalette(
          primary: Color(0xFF694A47),
          accent: Color(0xFF96C1C5),
          background: Color(0xFFF9F7F7),
          surface: Colors.white,
          header: Color(0xFFFFF0D3),
          textPrimary: Color(0xFF212121),
          textSecondary: Color(0xFF616161),
          textHint: Color(0xFF9E9E9E),
          divider: Color(0xFFE0E0E0),
        );
      case AppThemeId.sageGarden:
        return const AppPalette(
          primary: Color(0xFF4F6F52),
          accent: Color(0xFF9CAF88),
          background: Color(0xFFF7F5EC),
          surface: Colors.white,
          header: Color(0xFFE8EFE0),
          textPrimary: Color(0xFF2E3B2E),
          textSecondary: Color(0xFF5F6F61),
          textHint: Color(0xFF8C9A8D),
          divider: Color(0xFFDDE5D6),
        );
      case AppThemeId.warmLatte:
        return const AppPalette(
          primary: Color(0xFF8B5E3C),
          accent: Color(0xFFC8A27A),
          background: Color(0xFFFAF3E8),
          surface: Color(0xFFFFFDF8),
          header: Color(0xFFF0E0C8),
          textPrimary: Color(0xFF3E2B1D),
          textSecondary: Color(0xFF7A5B43),
          textHint: Color(0xFFA78B73),
          divider: Color(0xFFEADBC8),
        );
      case AppThemeId.oceanBreeze:
        return const AppPalette(
          primary: Color(0xFF2E6F95),
          accent: Color(0xFF7FC8E8),
          background: Color(0xFFF2F9FF),
          surface: Colors.white,
          header: Color(0xFFE1F2FB),
          textPrimary: Color(0xFF1E3A4C),
          textSecondary: Color(0xFF547A8F),
          textHint: Color(0xFF8AA9B9),
          divider: Color(0xFFD4E9F5),
        );
      case AppThemeId.lavenderDream:
        return const AppPalette(
          primary: Color(0xFF6D5B9E),
          accent: Color(0xFFB7A6E8),
          background: Color(0xFFF7F4FF),
          surface: Colors.white,
          header: Color(0xFFEDE6FF),
          textPrimary: Color(0xFF332B4D),
          textSecondary: Color(0xFF6B6088),
          textHint: Color(0xFF9C93B5),
          divider: Color(0xFFE3DAF5),
        );
      case AppThemeId.peachBlossom:
        return const AppPalette(
          primary: Color(0xFFD96F5E),
          accent: Color(0xFFF4A896),
          background: Color(0xFFFFF7F0),
          surface: Colors.white,
          header: Color(0xFFFFE6D6),
          textPrimary: Color(0xFF4A2E28),
          textSecondary: Color(0xFF8A5F55),
          textHint: Color(0xFFB99288),
          divider: Color(0xFFF5DDD1),
        );
      case AppThemeId.monochrome:
        return const AppPalette(
          primary: Color(0xFF37474F),
          accent: Color(0xFF9E9E9E),
          background: Color(0xFFF5F5F5),
          surface: Colors.white,
          header: Color(0xFFECEFF1),
          textPrimary: Color(0xFF212121),
          textSecondary: Color(0xFF616161),
          textHint: Color(0xFF9E9E9E),
          divider: Color(0xFFE0E0E0),
        );
    }
  }

  List<Color> get swatches {
    final p = palette;
    return [p.primary, p.accent, p.header];
  }

  static AppThemeId? fromStorage(String? value) {
    if (value == null) return null;
    for (final theme in AppThemeId.values) {
      if (theme.storageId == value) return theme;
    }
    return null;
  }
}

class AppPalette {
  final Color primary;
  final Color accent;
  final Color background;
  final Color surface;
  final Color header;
  final Color textPrimary;
  final Color textSecondary;
  final Color textHint;
  final Color divider;

  const AppPalette({
    required this.primary,
    required this.accent,
    required this.background,
    required this.surface,
    required this.header,
    required this.textPrimary,
    required this.textSecondary,
    required this.textHint,
    required this.divider,
  });

  Color get brown => primary;
  Color get teal => accent;
  Color get cream => header;
  Color get offWhite => background;
  Color get onPrimary => Colors.white;
  Color get bubbleOther => Color.lerp(surface, divider, 0.4)!;
  Color get subtle => Color.lerp(background, divider, 0.35)!;
  Color get surfaceAlt => Color.lerp(surface, divider, 0.25)!;
}

class ThemeController extends ChangeNotifier {
  static final ThemeController instance = ThemeController._internal();

  ThemeController._internal();

  static const String _storageKey = 'oneplace_theme';

  AppThemeId _themeId = AppThemeId.original;
  bool _initialized = false;

  AppThemeId get themeId => _themeId;
  AppPalette get palette => _themeId.palette;
  bool get isInitialized => _initialized;

  Future<void> init() async {
    if (_initialized) return;
    final prefs = await SharedPreferences.getInstance();
    _themeId = AppThemeIdX.fromStorage(prefs.getString(_storageKey)) ??
        AppThemeId.original;
    _initialized = true;
    notifyListeners();
  }

  Future<void> setTheme(AppThemeId id) async {
    _themeId = id;
    _initialized = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, id.storageId);
    notifyListeners();
  }

  Future<void> reset() => setTheme(AppThemeId.original);
}

class AppColors {
  static AppPalette get _p => ThemeController.instance.palette;

  static Color get primary => _p.primary;
  static Color get accent => _p.accent;
  static Color get background => _p.background;
  static Color get surface => _p.surface;
  static Color get header => _p.header;
  static Color get textPrimary => _p.textPrimary;
  static Color get textSecondary => _p.textSecondary;
  static Color get textHint => _p.textHint;
  static Color get divider => _p.divider;

  static Color get brown => _p.brown;
  static Color get teal => _p.teal;
  static Color get cream => _p.cream;
  static Color get offWhite => _p.offWhite;
  static Color get onPrimary => _p.onPrimary;
  static Color get bubbleOther => _p.bubbleOther;
  static Color get subtle => _p.subtle;
  static Color get surfaceAlt => _p.surfaceAlt;
}

ThemeData buildAppTheme(AppPalette p) {
  final scheme = ColorScheme.light(
    primary: p.primary,
    onPrimary: Colors.white,
    secondary: p.accent,
    onSecondary: p.textPrimary,
    surface: p.surface,
    onSurface: p.textPrimary,
    background: p.background,
    onBackground: p.textPrimary,
    error: const Color(0xFFB00020),
    onError: Colors.white,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    primaryColor: p.primary,
    scaffoldBackgroundColor: p.background,
    canvasColor: p.surface,
    cardColor: p.surface,
    hintColor: p.textHint,
    dividerColor: p.divider,
    disabledColor: p.divider,
    iconTheme: IconThemeData(color: p.primary),
    textTheme: Typography.blackMountainView.apply(
      bodyColor: p.textPrimary,
      displayColor: p.textPrimary,
      decorationColor: p.textPrimary,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.header,
      foregroundColor: p.primary,
      iconTheme: IconThemeData(color: p.primary),
      titleTextStyle: TextStyle(
        fontFamily: 'Kanit',
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: p.primary,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: p.primary,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: p.primary),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.primary,
        side: BorderSide(color: p.primary),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      hintStyle: TextStyle(color: p.textHint, fontFamily: 'Kanit'),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: p.divider),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: p.divider),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: p.primary, width: 1.5),
      ),
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      backgroundColor: p.header,
      selectedItemColor: p.primary,
      unselectedItemColor: p.textHint,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p.primary,
      foregroundColor: Colors.white,
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return p.primary;
        return p.textHint;
      }),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: p.primary,
      linearTrackColor: p.divider,
      circularTrackColor: p.divider,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.primary,
      contentTextStyle: const TextStyle(
        fontFamily: 'Kanit',
        color: Colors.white,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    dividerTheme: DividerThemeData(color: p.divider, thickness: 1),
  );
}
