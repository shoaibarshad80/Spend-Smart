import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/services/cloud_settings.dart';

enum ThemeModeChoice { light, dark, system }

/// Light / dark / system choice. An account setting: it follows the
/// user to any device they log in on (see CloudSettings).
class ThemeProvider extends ChangeNotifier {
  ThemeProvider() {
    _load();
    _settingsSub = CloudSettings.instance.changes.listen((_) => _load());
  }

  ThemeModeChoice _mode = ThemeModeChoice.system;
  ThemeModeChoice get mode => _mode;

  /// Flips to true after the first read of the saved choice, so the app
  /// does not flash the wrong theme while it is loading — including
  /// when the cloud could not be reached.
  bool _loaded = false;
  bool get isLoaded => _loaded;

  StreamSubscription<void>? _settingsSub;

  Future<void> _load() async {
    try {
      final settings = CloudSettings.instance;
      final ok = await settings.ensureLoaded();
      final raw = settings.getString(SettingKeys.themeMode);
      if (raw == null && !ok) return; // nothing to go on yet
      final mode = ThemeModeChoice.values.firstWhere(
        (m) => m.name == raw,
        orElse: () => ThemeModeChoice.system,
      );
      if (mode != _mode) {
        _mode = mode;
        notifyListeners();
      }
    } catch (_) {
      // Keep the default theme when the saved choice cannot be read.
    } finally {
      // The splash gate must open even if the read failed.
      if (!_loaded) {
        _loaded = true;
        notifyListeners();
      }
    }
  }

  Future<void> setMode(ThemeModeChoice mode) async {
    if (mode != _mode) {
      _mode = mode;
      notifyListeners();
    }
    await CloudSettings.instance.set(SettingKeys.themeMode, mode.name);
  }

  @override
  void dispose() {
    _settingsSub?.cancel();
    super.dispose();
  }
}
