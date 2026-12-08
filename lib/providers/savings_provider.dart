import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Monthly savings plan — an amount the user sets aside from their
/// income every month. It is NOT a spending category: the amount is
/// subtracted from the monthly budget automatically (see
/// `BudgetProvider.autoAdjust`), so the budget the user can actually
/// spend becomes "income − savings".
///
/// Persisted to SharedPreferences like the other preference providers.
/// (The Supabase schema has no savings-plan table yet; when one is
/// added, sync can mirror this provider the same way IncomeProvider
/// does — the notifyListeners contract already supports that.)
class SavingsProvider extends ChangeNotifier {
  static const _kAmount = 'spendsmart.savings_monthly';
  static const _kEnabled = 'spendsmart.savings_enabled';

  bool _enabled = false;
  double _amount = 0;

  SavingsProvider() {
    _loadFromPrefs();
  }

  /// Whether a savings plan is active at all.
  bool get enabled => _enabled;

  /// Effective monthly savings — 0 while the plan is disabled.
  double get monthlyAmount => _enabled ? _amount : 0;

  /// Stores the plan. [amount] is clamped to non-negative values.
  Future<void> setPlan({required bool enabled, required double amount}) async {
    _enabled = enabled;
    _amount = amount < 0 ? 0 : amount;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kEnabled, _enabled);
      await prefs.setDouble(_kAmount, _amount);
    } catch (_) {
      // Preferences unavailable — keep the in-memory plan.
    }
  }

  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(_kEnabled) ?? false;
      _amount = prefs.getDouble(_kAmount) ?? 0;
      notifyListeners();
    } catch (_) {
      // Keep defaults when preferences cannot be read.
    }
  }
}
