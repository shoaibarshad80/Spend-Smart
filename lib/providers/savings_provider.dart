import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/services/cloud_settings.dart';

/// Monthly savings plan — an amount the user sets aside from their
/// income every month. It is NOT a spending category: the amount is
/// subtracted from the monthly budget automatically (see
/// `BudgetProvider.autoAdjust`), so the budget the user can actually
/// spend becomes "income − savings".
///
/// The plan is an account setting (see CloudSettings): it is kept on
/// this device and mirrored to the signed-in user's cloud settings, so
/// a new device restores it after a login.
class SavingsProvider extends ChangeNotifier {
  SavingsProvider() {
    _load();
    _settingsSub = CloudSettings.instance.changes.listen((_) => _load());
  }

  bool _enabled = false;
  double _amount = 0;
  bool _loaded = false;
  StreamSubscription<void>? _settingsSub;

  /// Whether a savings plan is active at all.
  bool get enabled => _enabled;

  /// Effective monthly savings — 0 while the plan is disabled.
  double get monthlyAmount => _enabled ? _amount : 0;

  /// True once the plan is known for the signed-in account: read from
  /// the cloud, or from this device when no account is signed in. The
  /// auto-budget waits for it instead of recalculating from a plan that
  /// has not arrived yet.
  bool get isLoaded => _loaded;

  /// Stores the plan. [amount] is clamped to non-negative values.
  Future<void> setPlan({required bool enabled, required double amount}) async {
    final next = amount < 0 ? 0.0 : amount;
    if (enabled != _enabled || next != _amount) {
      _enabled = enabled;
      _amount = next;
      notifyListeners();
    }
    await CloudSettings.instance.set(SettingKeys.savingsEnabled, _enabled);
    await CloudSettings.instance.set(SettingKeys.savingsMonthly, _amount);
  }

  Future<void> _load() async {
    final settings = CloudSettings.instance;
    final ok = await settings.ensureLoaded();
    final enabled = settings.getBool(SettingKeys.savingsEnabled);
    final amount = settings.getDouble(SettingKeys.savingsMonthly);
    if (enabled == null && amount == null && !ok) {
      // The cloud could not be read and this device has no copy yet —
      // keep whatever this session already holds.
      return;
    }
    final nextEnabled = enabled ?? false;
    final nextAmount = amount ?? 0;
    if (ok == _loaded && nextEnabled == _enabled && nextAmount == _amount) {
      return;
    }
    _enabled = nextEnabled;
    _amount = nextAmount;
    _loaded = ok;
    notifyListeners();
  }

  @override
  void dispose() {
    _settingsSub?.cancel();
    super.dispose();
  }
}
