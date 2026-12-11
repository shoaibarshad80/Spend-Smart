import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/budget.dart';
import '../core/services/supabase_service.dart';
import '../data/repositories/budget_repository.dart';

class BudgetProvider extends ChangeNotifier {
  static const _kAutoBudget = 'spendsmart.auto_budget';

  BudgetProvider() {
    _loadAutoFlag();
    _loadFromSupabase();
    _listenRemote();
  }

  // No mock budget: the limit starts at 0 and is set by the user in the
  // first-run setup (income − savings, or a fixed amount). Until then
  // every screen shows its empty/zero state.
  Budget _budget = const Budget(monthlyLimit: 0);

  /// Auto-budget mode (default ON): the monthly limit is recomputed as
  /// "income − savings" every time income or the savings plan changes,
  /// so the budget grows as income grows and shrinks by the amount the
  /// user sets aside. See autoAdjust + the provider binder in main.dart.
  bool _autoBudget = true;

  // ---------- Supabase sync ----------
  final BudgetRepository _repo = BudgetRepository();

  /// Picks up the stored monthly limit once Supabase is ready.
  Future<void> _loadFromSupabase() async {
    if (!SupabaseService.instance.isReady) return;
    final limit = await _repo.loadMonthlyLimit();
    if (limit != null) {
      _budget = Budget(monthlyLimit: limit);
      notifyListeners();
    }
  }

  // ---------- Live sync (Supabase Realtime) ----------
  StreamSubscription<String>? _remoteSub;
  Timer? _reloadDebounce;

  /// Refreshes this provider whenever its cloud table changes — edits
  /// made on another device show up here live.
  void _listenRemote() {
    if (!SupabaseService.instance.isReady) return;
    _remoteSub = SupabaseService.instance.tableChanges
        .where((table) => table == 'budgets')
        .listen((_) => _scheduleRemoteReload());
  }

  /// Coalesces bursts of change events into a single reload so a run of
  /// cloud updates only triggers one refresh.
  void _scheduleRemoteReload() {
    _reloadDebounce?.cancel();
    _reloadDebounce = Timer(const Duration(milliseconds: 600), () {
      unawaited(_loadFromSupabase());
    });
  }

  Budget get budget => _budget;

  double get monthlyLimit => _budget.monthlyLimit;

  bool get autoBudgetEnabled => _autoBudget;

  Future<void> _loadAutoFlag() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getBool(_kAutoBudget);
      if (stored != null) {
        _autoBudget = stored;
        notifyListeners();
      }
    } catch (_) {
      // Preferences unavailable — keep the default (auto ON).
    }
  }

  Future<void> setAutoBudgetEnabled(bool enabled) async {
    if (_autoBudget == enabled) return;
    _autoBudget = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kAutoBudget, enabled);
    } catch (_) {
      // Keep the in-memory flag even if persistence fails.
    }
  }

  /// Recomputes the monthly limit from income and savings. Only acts
  /// when auto-budget is ON and income is actually set (> 0), so a
  /// fresh install keeps the built-in default limit until the user
  /// records an income. Called by the provider binder in main.dart on
  /// every income / savings change — and once at startup.
  void autoAdjust(double incomeTotal, double savingsMonthly) {
    if (!_autoBudget) return;
    if (incomeTotal <= 0) return;
    final target = incomeTotal - savingsMonthly;
    final clamped = target < 0 ? 0.0 : target;
    if ((clamped - _budget.monthlyLimit).abs() < 0.01) return;
    _budget = Budget(monthlyLimit: clamped);
    unawaited(_repo.saveMonthlyLimit(clamped));
    notifyListeners();
  }

  void updateBudget(double newLimit) {
    _budget = Budget(monthlyLimit: newLimit);
    unawaited(_repo.saveMonthlyLimit(newLimit));
    notifyListeners();
  }

  @override
  void dispose() {
    _remoteSub?.cancel();
    _reloadDebounce?.cancel();
    super.dispose();
  }
}
