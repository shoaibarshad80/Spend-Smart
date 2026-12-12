import 'dart:async';

import 'package:flutter/foundation.dart';
import '../core/services/cloud_settings.dart';
import '../core/utils/formatters.dart';

/// User-selectable currency. PKR by default. An account setting: it
/// follows the user to any device they log in on (see CloudSettings).
class CurrencyProvider extends ChangeNotifier {
  CurrencyProvider() {
    _load();
    _settingsSub = CloudSettings.instance.changes.listen((_) => _load());
  }

  String _symbol = 'Rs.';
  String _locale = 'en_PK';
  String _id = 'PKR';
  StreamSubscription<void>? _settingsSub;

  String get id => _id;
  String get symbol => _symbol;

  static const List<({String id, String name, String symbol, String locale})> options = [
    (id: 'PKR', name: 'Pakistani Rupee', symbol: 'Rs.', locale: 'en_PK'),
    (id: 'USD', name: 'US Dollar', symbol: '\$', locale: 'en_US'),
    (id: 'EUR', name: 'Euro', symbol: '€', locale: 'en_IE'),
    (id: 'GBP', name: 'British Pound', symbol: '£', locale: 'en_GB'),
  ];

  Future<void> _load() async {
    try {
      final settings = CloudSettings.instance;
      final ok = await settings.ensureLoaded();
      final id = settings.getString(SettingKeys.currency);
      if (id == null && !ok) return; // nothing to go on yet
      final next = _option(id).id;
      if (next == _id) return;
      _apply(next);
      notifyListeners();
    } catch (_) {
      // Keep the default currency when the saved one cannot be read.
    }
  }

  Future<void> setCurrency(String id) async {
    final changed = _option(id).id != _id;
    _apply(id);
    if (changed) notifyListeners();
    await CloudSettings.instance.set(SettingKeys.currency, _id);
  }

  ({String id, String name, String symbol, String locale}) _option(String? id) =>
      options.firstWhere((x) => x.id == id, orElse: () => options.first);

  void _apply(String id) {
    final o = _option(id);
    _id = o.id;
    _symbol = o.symbol;
    _locale = o.locale;
    Formatters.setCurrency(_symbol, _locale);
  }

  @override
  void dispose() {
    _settingsSub?.cancel();
    super.dispose();
  }
}
