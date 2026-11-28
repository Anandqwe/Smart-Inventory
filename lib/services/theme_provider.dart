import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeProvider with ChangeNotifier {
  static const String _themeKey = 'user_theme_preference';

  ThemeMode _themeMode;
  bool _hasUserUpdated = false;
  bool _isDisposed = false;

  ThemeMode get themeMode => _themeMode;
  bool get isDarkMode => _themeMode == ThemeMode.dark;
  bool get isSystemMode => _themeMode == ThemeMode.system;

  ThemeProvider({ThemeMode? initialThemeMode})
      : _themeMode = initialThemeMode ?? ThemeMode.system {
    if (initialThemeMode == null) {
      _loadTheme();
    }
  }

  /// Optional helper to preload the saved theme in `main()` before `runApp()`
  /// to eliminate any startup theme flash.
  static Future<ThemeMode> loadSavedThemeMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return _parseThemeMode(prefs.getString(_themeKey));
    } catch (e) {
      if (kDebugMode) {
        debugPrint('ThemeProvider: Failed to load saved theme: $e');
      }
      return ThemeMode.system;
    }
  }

  static ThemeMode _parseThemeMode(String? savedThemeStr) {
    if (savedThemeStr == null || savedThemeStr.isEmpty) {
      return ThemeMode.system;
    }
    return ThemeMode.values.firstWhere(
          (mode) => mode.name == savedThemeStr || mode.toString() == savedThemeStr,
      orElse: () => ThemeMode.system,
    );
  }

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  /// Updates the active theme mode and persists it to disk.
  Future<void> setThemeMode(ThemeMode mode) async {
    _hasUserUpdated = true;
    if (_themeMode == mode) return;

    _themeMode = mode;
    _safeNotify();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_themeKey, mode.name);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('ThemeProvider: Failed to save theme: $e');
      }
    }
  }

  /// Legacy support for existing settings toggle switch.
  Future<void> toggleTheme(bool value) async {
    final targetMode = value ? ThemeMode.dark : ThemeMode.light;
    await setThemeMode(targetMode);
  }

  Future<void> _loadTheme() async {
    final loadedMode = await loadSavedThemeMode();
    if (_isDisposed || _hasUserUpdated) return;

    if (_themeMode != loadedMode) {
      _themeMode = loadedMode;
      _safeNotify();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}