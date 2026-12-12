import 'dart:async';

import 'package:flutter/foundation.dart';
import '../core/services/cloud_settings.dart';

class AppLanguage {
  final String id;
  final String name;
  final String nativeName;
  final String flag;

  const AppLanguage({
    required this.id,
    required this.name,
    required this.nativeName,
    required this.flag,
  });
}

class LanguageProvider extends ChangeNotifier {
  LanguageProvider() {
    _load();
    _settingsSub = CloudSettings.instance.changes.listen((_) => _load());
  }

  AppLanguage _currentLanguage = options[0]; // Default English
  StreamSubscription<void>? _settingsSub;

  AppLanguage get currentLanguage => _currentLanguage;

  static const List<AppLanguage> options = [
    AppLanguage(id: 'en', name: 'English', nativeName: 'English', flag: '🇬🇧'),
    AppLanguage(id: 'ur', name: 'Urdu', nativeName: 'اردو', flag: '🇵🇰'),
    AppLanguage(id: 'es', name: 'Spanish', nativeName: 'Español', flag: '🇪🇸'),
    AppLanguage(id: 'hi', name: 'Hindi', nativeName: 'हिन्दी', flag: '🇮🇳'),
  ];

  /// Restores the saved language — the choice used to be lost on every
  /// restart, and now follows the account to other devices as well.
  Future<void> _load() async {
    try {
      final settings = CloudSettings.instance;
      final ok = await settings.ensureLoaded();
      final id = settings.getString(SettingKeys.language);
      if (id == null && !ok) return; // nothing to go on yet
      final lang = _option(id);
      if (lang.id == _currentLanguage.id) return;
      _currentLanguage = lang;
      notifyListeners();
    } catch (_) {
      // Keep the default language when the saved one cannot be read.
    }
  }

  Future<void> setLanguage(String id) async {
    final lang = _option(id);
    if (_currentLanguage.id != lang.id) {
      _currentLanguage = lang;
      notifyListeners();
    }
    await CloudSettings.instance.set(SettingKeys.language, lang.id);
  }

  AppLanguage _option(String? id) =>
      options.firstWhere((l) => l.id == id, orElse: () => options[0]);

  @override
  void dispose() {
    _settingsSub?.cancel();
    super.dispose();
  }
}
