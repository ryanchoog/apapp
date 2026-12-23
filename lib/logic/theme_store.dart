import 'package:flutter/material.dart';

import '../data/settings_repository.dart';

/// Light, dark, or follow the phone. The choice is saved, so it survives a
/// restart.
class ThemeStore extends ChangeNotifier {
  ThemeStore(this._storage);

  final ThemeStorage _storage;

  ThemeMode _mode = ThemeMode.system;
  ThemeMode get mode => _mode;

  /// Saved numbers: 0 = system, 1 = light, 2 = dark. Anything else (or
  /// nothing saved) means follow the system.
  static int encode(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.system:
        return 0;
      case ThemeMode.light:
        return 1;
      case ThemeMode.dark:
        return 2;
    }
  }

  static ThemeMode decode(int? value) {
    switch (value) {
      case 1:
        return ThemeMode.light;
      case 2:
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  Future<void> load() async {
    try {
      _mode = decode(await _storage.read());
    } catch (e) {
      debugPrint('Could not load theme: $e');
    }
    notifyListeners();
  }

  /// Applies the choice straight away; if saving fails the choice still holds
  /// for this session.
  Future<void> setMode(ThemeMode mode) async {
    if (mode == _mode) return;
    _mode = mode;
    notifyListeners();
    try {
      await _storage.write(encode(mode));
    } catch (e) {
      debugPrint('Could not save theme: $e');
    }
  }
}
