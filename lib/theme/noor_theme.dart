import 'package:flutter/material.dart';

/// One palette for all screens; warm neutral surfaces and restrained green.
abstract final class NoorTheme {
  static const seed = Color(0xFF23634E);
  static const nightPaper = Color(0xFF14211C);
  static const gold = Color(0xFFE7CC8E);

  static ThemeData build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final palette = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
    final scheme = dark
        ? palette.copyWith(
            primary: const Color(0xFFA8D7BD),
            onPrimary: const Color(0xFF163C2F),
            primaryContainer: const Color(0xFF234F3D),
            onPrimaryContainer: const Color(0xFFD9F2E5),
            secondary: gold,
            onSecondary: const Color(0xFF3C3017),
            secondaryContainer: const Color(0xFF534424),
            onSecondaryContainer: const Color(0xFFF3E0B0),
            surface: const Color(0xFF1C2A25),
            surfaceContainerLowest: const Color(0xFF101B18),
            surfaceContainerLow: const Color(0xFF182520),
            surfaceContainer: const Color(0xFF22332C),
            surfaceContainerHigh: const Color(0xFF293C33),
            surfaceContainerHighest: const Color(0xFF32483D),
            onSurface: const Color(0xFFE7EFE9),
            onSurfaceVariant: const Color(0xFFB0C1B6),
            outline: const Color(0xFF809588),
            outlineVariant: const Color(0xFF354940),
          )
        : palette.copyWith(
            primary: seed,
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFFDFEEE4),
            onPrimaryContainer: const Color(0xFF21483A),
            secondary: const Color(0xFF745921),
            onSecondary: Colors.white,
            secondaryContainer: const Color(0xFFF1E5C9),
            onSecondaryContainer: const Color(0xFF574219),
            surface: const Color(0xFFFFFEFA),
            surfaceContainerLowest: Colors.white,
            surfaceContainerLow: const Color(0xFFFAFAF5),
            surfaceContainer: const Color(0xFFEDF1EB),
            surfaceContainerHigh: const Color(0xFFE7ECE5),
            surfaceContainerHighest: const Color(0xFFE0E7DF),
            onSurface: const Color(0xFF202D28),
            onSurfaceVariant: const Color(0xFF56645E),
            outline: const Color(0xFF818E84),
            outlineVariant: const Color(0xFFD8E1D9),
          );
    final background = dark
        ? const Color(0xFF101B18)
        : const Color(0xFFF5F4EE);
    final radius = BorderRadius.circular(16);
    final rounded = RoundedRectangleBorder(borderRadius: radius);
    final border = OutlineInputBorder(borderRadius: radius,
      borderSide: BorderSide(color: scheme.outlineVariant));
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: 'NotoSansArabic',
      fontFamilyFallback: const ['Roboto'],
      scaffoldBackgroundColor: background,
      appBarTheme: AppBarThemeData(
        backgroundColor: background,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(fontFamily: 'NotoSansArabic',
          color: scheme.onSurface, fontSize: 19, fontWeight: FontWeight.w700),
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
        shape: RoundedRectangleBorder(borderRadius: radius,
          side: BorderSide(color: scheme.outlineVariant)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 70,
        indicatorColor: scheme.primaryContainer,
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w400,
          color: states.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant,
        )),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: scheme.surface,
        border: border,
        enabledBorder: border,
        focusedBorder: OutlineInputBorder(borderRadius: radius,
          borderSide: BorderSide(color: scheme.primary, width: 1.5)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
      listTileTheme: ListTileThemeData(
        shape: rounded,
        iconColor: scheme.primary,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(shape: rounded, minimumSize: const Size(0, 45)),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(shape: rounded, minimumSize: const Size(0, 45)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 9, vertical: 10)),
          shape: WidgetStatePropertyAll(rounded),
        ),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 18),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.surfaceContainerHighest,
        linearMinHeight: 7,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: rounded,
      ),
    );
    return base.copyWith(
      textTheme: base.textTheme.copyWith(
        titleLarge: base.textTheme.titleLarge?.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
        titleMedium: base.textTheme.titleMedium?.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
        bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 15, height: 1.55),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 14, height: 1.55),
        labelLarge: base.textTheme.labelLarge?.copyWith(fontSize: 13, fontWeight: FontWeight.w700),
      ),
    );
  }
}
