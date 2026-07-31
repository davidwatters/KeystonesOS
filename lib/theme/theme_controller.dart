import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeController extends ChangeNotifier {
  ThemeController._(this._accentColor, this._backgroundColor);

  static const _accentKey = 'keystonesos.v1.accent_color';
  static const _backgroundKey = 'keystonesos.v1.background_color';

  Color _accentColor;
  Color _backgroundColor;

  Color get accentColor => _accentColor;
  Color get backgroundColor => _backgroundColor;

  static Future<ThemeController> load() async {
    final prefs = await SharedPreferences.getInstance();
    final accent = prefs.getInt(_accentKey) ?? 0xFF168BFF;
    final background = prefs.getInt(_backgroundKey) ?? 0xFF0B111A;
    return ThemeController._(Color(accent), Color(background));
  }

  Future<void> setAccentColor(Color color) async {
    _accentColor = color;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_accentKey, color.toARGB32());
  }

  Future<void> setBackgroundColor(Color color) async {
    _backgroundColor = color;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_backgroundKey, color.toARGB32());
  }

  Future<void> resetAccentColor() => setAccentColor(const Color(0xFF168BFF));
  Future<void> resetBackgroundColor() => setBackgroundColor(const Color(0xFF0B111A));
}
