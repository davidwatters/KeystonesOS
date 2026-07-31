import 'package:flutter/material.dart';

class KeystonesTheme {
  static const defaultSeed = Color(0xFF168BFF);
  static const defaultBackground = Color(0xFF0B111A);
  static const success = Color(0xFF58D26F);
  static const warning = Color(0xFFFFC857);
  static const danger = Color(0xFFFF7272);

  static Color _shift(Color color, double amount) {
    final hsl = HSLColor.fromColor(color);
    return hsl.withLightness((hsl.lightness + amount).clamp(0.02, 0.94)).toColor();
  }

  static ThemeData dark([
    Color seed = defaultSeed,
    Color background = defaultBackground,
  ]) {
    final panel = _shift(background, .045);
    final panelRaised = _shift(background, .085);
    final navigation = _shift(background, .025);
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.dark,
      surface: panel,
    ).copyWith(
      surface: panel,
      surfaceContainerLow: panel,
      surfaceContainer: panelRaised,
      surfaceContainerHigh: _shift(background, .12),
    );

    return ThemeData(
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      dialogTheme: DialogThemeData(backgroundColor: panelRaised),
      useMaterial3: true,
      cardTheme: CardThemeData(
        color: panel,
        elevation: 0,
        margin: EdgeInsets.zero,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: navigation,
        indicatorColor: seed.withValues(alpha: .28),
        selectedIconTheme: const IconThemeData(color: Colors.white),
        selectedLabelTextStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: const OutlineInputBorder(),
        filled: true,
        fillColor: panelRaised,
      ),
    );
  }
}
