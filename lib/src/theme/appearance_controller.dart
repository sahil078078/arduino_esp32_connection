import 'package:flutter/material.dart';

import '../services/arduino_sketch_store.dart';

class AppearanceController extends ChangeNotifier {
  final ArduinoSketchStore _store;
  ThemeMode _mode = ThemeMode.system;
  bool _changed = false;
  bool _disposed = false;

  AppearanceController([ArduinoSketchStore? store])
    : _store = store ?? ArduinoSketchStore('appearance.json') {
    _load();
  }

  ThemeMode get mode => _mode;

  Future<void> _load() async {
    try {
      final data = await _store.load();
      if (_changed || _disposed) return;
      _mode = ThemeMode.values.firstWhere(
        (mode) => mode.name == data?['theme'],
        orElse: () => ThemeMode.system,
      );
      notifyListeners();
    } catch (error) {
      debugPrint('Could not read appearance settings: $error');
    }
  }

  Future<void> setMode(ThemeMode mode) async {
    _changed = true;
    _mode = mode;
    notifyListeners();
    try {
      await _store.save({'theme': mode.name});
    } catch (error) {
      debugPrint('Could not save appearance settings: $error');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
