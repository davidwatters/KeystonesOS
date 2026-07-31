import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/printer_profile.dart';

class ProfileStore {
  static const _key = 'keystonesos.printers.v2';

  Future<List<PrinterProfile>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final values = prefs.getStringList(_key) ?? const [];
    return values.map((value) {
      try {
        return PrinterProfile.fromJson(Map<String, dynamic>.from(jsonDecode(value) as Map));
      } catch (_) {
        return null;
      }
    }).whereType<PrinterProfile>().toList();
  }

  Future<void> save(List<PrinterProfile> profiles) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, profiles.map((p) => jsonEncode(p.toJson())).toList());
  }
}
