import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_motion.dart';
import 'app_typography.dart';

/// Central ThemeData factory for Quiz_App.
///
/// Both light and dark schemes are kept consistent with the brand.
class AppTheme {
  AppTheme._();

  static const ColorScheme _lightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: AppColors.emerald600,
    onPrimary: AppColors.white,
    primaryContainer: AppColors.emerald100,
    onPrimaryContainer: AppColors.emerald900,
    secondary: AppColors.blue500,
    onSecondary: AppColors.white,
    secondaryContainer: AppColors.blue100,
    onSecondaryContainer: AppColors.blue900,
    tertiary: AppColors.emerald400,
    onTertiary: AppColors.white,
    tertiaryContainer: AppColors.emerald50,
    onTertiaryContainer: AppColors.emerald900,
    error: AppColors.error,
    onError: AppColors.white,
    errorContainer: Color(0xFFFEE2E2),
    onErrorContainer: Color(0xFF991B1B),
    surface: AppColors.offWhite,
    onSurface: AppColors.slate800,
    surfaceContainerHighest: AppColors.white,
    surfaceContainerHigh: AppColors.white,
    surfaceContainer: AppColors.offWhite,
    surfaceContainerLow: AppColors.offWhite,
    surfaceContainerLowest: AppColors.white,
    onSurfaceVariant: AppColors.slate500,
    outline: AppColors.slate200,
    outlineVariant: AppColors.slate100,
    shadow: Color(0x1F0F172A),
    scrim: Color(0xCC0F172A),
    inverseSurface: AppColors.slate900,
    onInverseSurface: AppColors.white,
    inversePrimary: AppColors.emerald300,
  );

  static ThemeData light = _buildTheme(_lightScheme, Brightness.light);

  static const ColorScheme _darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: AppColors.emerald400,
    onPrimary: AppColors.emerald900,
    primaryContainer: AppColors.emerald700,
    onPrimaryContainer: AppColors.emerald100,
    secondary: AppColors.blue400,
    onSecondary: AppColors.blue900,
    secondaryContainer: AppColors.blue700,
    onSecondaryContainer: AppColors.blue100,
    tertiary: AppColors.emerald300,
    onTertiary: AppColors.emerald900,
    tertiaryContainer: AppColors.emerald800,
    onTertiaryContainer: AppColors.emerald100,
    error: AppColors.error,
    onError: AppColors.white,
    errorContainer: Color(0xFF7F1D1D),
    onErrorContainer: Color(0xFFFECACA),
    surface: AppColors.slate900,
    onSurface: AppColors.slate100,
    surfaceContainerHighest: Color(0xFF0F1B2D),
    surfaceContainerHigh: Color(0xFF0B1626),
    surfaceContainer: AppColors.slate900,
    surfaceContainerLow: Color(0xFF0B1424),
    surfaceContainerLowest: AppColors.slate900,
    onSurfaceVariant: AppColors.slate300,
    outline: AppColors.slate600,
    outlineVariant: AppColors.slate700,
    shadow: Color(0xCC000000),
    scrim: Color(0xCC000000),
    inverseSurface: AppColors.white,
    onInverseSurface: AppColors.slate900,
    inversePrimary: AppColors.emerald600,
  );

  static ThemeData dark = _buildTheme(_darkScheme, Brightness.dark);

  static ThemeData _buildTheme(ColorScheme scheme, Brightness brightness) {
    final textTheme = AppTypography.buildTextTheme(brightness);
    final isDark = brightness == Brightness.dark;

    // Local helpers — pure TextStyle, zero google_fonts dependency.
    const family = 'sans-serif';
    TextStyle ts(
      double size,
      FontWeight weight, {
      Color? color,
      double letterSpacing = 0,
    }) => TextStyle(
      fontFamily: family,
      fontSize: size,
      fontWeight: weight,
      letterSpacing: letterSpacing,
      color: color,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: isDark ? AppColors.slate900 : AppColors.offWhite,
      canvasColor: scheme.surface,
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      splashFactory: InkSparkle.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: ZoomPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: ZoomPageTransitionsBuilder(),
          TargetPlatform.linux: ZoomPageTransitionsBuilder(),
        },
      ),
      visualDensity: VisualDensity.standard,
      extensions: [BrandColors(brightness: brightness)],
    );

    return base.copyWith(
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: ts(
          20,
          FontWeight.w800,
          color: scheme.onSurface,
          letterSpacing: -0.5,
        ),
        iconTheme: IconThemeData(color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: scheme.outlineVariant, width: 1),
        ),
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
        hintStyle: ts(14, FontWeight.w500, color: scheme.onSurfaceVariant),
        labelStyle: ts(14, FontWeight.w600, color: scheme.onSurfaceVariant),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: scheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: scheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: scheme.error, width: 1.6),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          minimumSize: const Size(double.infinity, 54),
          maximumSize: const Size(double.infinity, 54),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: ts(15, FontWeight.w700, letterSpacing: 0.1),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          minimumSize: const Size(double.infinity, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: ts(14, FontWeight.w700, letterSpacing: 0.1),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.primary,
          minimumSize: const Size(double.infinity, 52),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          side: BorderSide(color: scheme.outline),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: ts(14, FontWeight.w700, letterSpacing: 0.1),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: scheme.primary,
          textStyle: ts(14, FontWeight.w700, letterSpacing: 0.1),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        labelStyle: ts(12, FontWeight.w700, color: scheme.onSurface),
        side: BorderSide(color: scheme.outlineVariant),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        selectedColor: scheme.primaryContainer,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 24,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.surfaceContainerHigh,
        circularTrackColor: scheme.surfaceContainerHigh,
        linearMinHeight: 6,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: scheme.primary,
        unselectedLabelColor: scheme.onSurfaceVariant,
        labelStyle: ts(14, FontWeight.w800),
        unselectedLabelStyle: ts(14, FontWeight.w600),
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: scheme.primary, width: 3),
          insets: const EdgeInsets.symmetric(horizontal: 24),
        ),
        indicatorSize: TabBarIndicatorSize.label,
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        selectedItemColor: scheme.primary,
        unselectedItemColor: scheme.onSurfaceVariant,
        showUnselectedLabels: true,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
        selectedLabelStyle: ts(12, FontWeight.w700),
        unselectedLabelStyle: ts(12, FontWeight.w600),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        indicatorColor: scheme.primaryContainer,
        labelTextStyle: WidgetStateProperty.all(ts(12, FontWeight.w700)),
        height: 68,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? AppColors.slate700 : AppColors.slate800,
        contentTextStyle: ts(14, FontWeight.w600, color: AppColors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        titleTextStyle: ts(
          22,
          FontWeight.w800,
          color: scheme.onSurface,
          letterSpacing: -0.4,
        ),
        contentTextStyle: ts(
          14,
          FontWeight.w500,
          color: scheme.onSurfaceVariant,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLowest,
        modalBackgroundColor: scheme.surfaceContainerLowest,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        showDragHandle: true,
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: scheme.onSurface),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        textColor: scheme.onSurface,
        titleTextStyle: ts(16, FontWeight.w700, color: scheme.onSurface),
        subtitleTextStyle: ts(
          13,
          FontWeight.w500,
          color: scheme.onSurfaceVariant,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : scheme.onSurfaceVariant,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.surfaceContainerHigh,
        ),
      ),
    );
  }
}

/// Theme extension that exposes brand-specific decoration tokens
/// in a strongly typed manner.
class BrandColors extends ThemeExtension<BrandColors> {
  final Brightness brightness;
  const BrandColors({required this.brightness});

  bool get isDark => brightness == Brightness.dark;

  Color get subtleSurface =>
      isDark ? const Color(0xFF0F1B2D) : const Color(0xFFF1F5F9);

  Color get subtleText => isDark ? AppColors.slate300 : AppColors.slate500;

  @override
  BrandColors copyWith({Brightness? brightness}) =>
      BrandColors(brightness: brightness ?? this.brightness);

  @override
  BrandColors lerp(ThemeExtension<BrandColors>? other, double t) => this;
}

/// Page transition helper.
PageRoute<T> fadeThroughPageRoute<T>(Widget child) {
  return PageRouteBuilder<T>(
    transitionDuration: AppMotion.medium,
    reverseTransitionDuration: AppMotion.fast,
    pageBuilder: (ctx, anim, sec) => child,
    transitionsBuilder: (ctx, anim, sec, child) {
      return FadeTransition(
        opacity: CurvedAnimation(parent: anim, curve: AppMotion.entrance),
        child: child,
      );
    },
  );
}
