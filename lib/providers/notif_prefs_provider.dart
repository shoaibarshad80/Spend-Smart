import 'dart:async';

import 'package:flutter/foundation.dart';
import '../core/services/cloud_settings.dart';

/// Notification preference toggles (4 switches in Settings). Account
/// settings: they follow the user to any device they log in on.
class NotifPrefsProvider extends ChangeNotifier {
  NotifPrefsProvider() {
    _load();
    _settingsSub = CloudSettings.instance.changes.listen((_) => _load());
  }

  bool _budgetAlerts = true;
  bool _lowBalance = true;
  bool _goalUpdates = true;
  // Savings reminder toggle (weekly nudge while the monthly savings
  // plan is still unmet).
  bool _savingsReminders = true;
  StreamSubscription<void>? _settingsSub;

  bool get budgetAlerts => _budgetAlerts;
  bool get lowBalance => _lowBalance;
  bool get goalUpdates => _goalUpdates;
  bool get savingsReminders => _savingsReminders;

  Future<void> _load() async {
    try {
      final settings = CloudSettings.instance;
      final ok = await settings.ensureLoaded();
      final budget = settings.getBool(SettingKeys.notifBudget);
      final low = settings.getBool(SettingKeys.notifLowBalance);
      final goals = settings.getBool(SettingKeys.notifGoals);
      final savings = settings.getBool(SettingKeys.notifSavings);
      if (budget == null && low == null && goals == null && savings == null && !ok) {
        return; // nothing to go on yet
      }
      final nextBudget = budget ?? true;
      final nextLow = low ?? true;
      final nextGoals = goals ?? true;
      final nextSavings = savings ?? true;
      if (nextBudget == _budgetAlerts &&
          nextLow == _lowBalance &&
          nextGoals == _goalUpdates &&
          nextSavings == _savingsReminders) {
        return;
      }
      _budgetAlerts = nextBudget;
      _lowBalance = nextLow;
      _goalUpdates = nextGoals;
      _savingsReminders = nextSavings;
      notifyListeners();
    } catch (_) {
      // Keep the defaults when the saved toggles cannot be read.
    }
  }

  Future<void> setBudgetAlerts(bool v) async {
    _budgetAlerts = v;
    notifyListeners();
    await CloudSettings.instance.set(SettingKeys.notifBudget, v);
  }

  Future<void> setLowBalance(bool v) async {
    _lowBalance = v;
    notifyListeners();
    await CloudSettings.instance.set(SettingKeys.notifLowBalance, v);
  }

  Future<void> setGoalUpdates(bool v) async {
    _goalUpdates = v;
    notifyListeners();
    await CloudSettings.instance.set(SettingKeys.notifGoals, v);
  }

  Future<void> setSavingsReminders(bool v) async {
    _savingsReminders = v;
    notifyListeners();
    await CloudSettings.instance.set(SettingKeys.notifSavings, v);
  }

  @override
  void dispose() {
    _settingsSub?.cancel();
    super.dispose();
  }
}
