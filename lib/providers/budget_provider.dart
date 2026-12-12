import 'dart:async';

import 'package:flutter/foundation.dart';
import '../models/budget.dart';
import '../core/services/cloud_settings.dart';
import '../core/services/supabase_service.dart';
import '../data/repositories/budget_repository.dart';

class BudgetProvider extends ChangeNotifier {
  BudgetProvider() {
    _loadAutoFlag();
    _loadFromSupabase();
    _listenRemote();
    _settingsSub = CloudSettings.instance.changes.listen((_) => _loadAutoFlag());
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

  /// True once the auto-budget switch is known for the signed-in
  /// account. Until then the limit is not recalculated, so a fixed
  /// budget is never overwritten by a guess made before the account's
  /// settings arrived.
  bool _loaded = false;

  // ---------- Supabase sync ----------
  final BudgetRepository _repo = BudgetRepository();
  StreamSubscription<void>? _settingsSub;

  /// Picks up the stored monthly limit once Supabase is ready. The
  /// cloud row is the truth — no row means no limit yet.
  Future<void> _loadFromSupabase() async {
    if (!SupabaseService.instance.isReady) return;
    final limit = await _repo.loadMonthlyLimit();
    if (limit == null) return; // could not be read — keep what is shown
    if ((limit - _budget.monthlyLimit).abs() < 0.01) return;
    _budget = Budget(monthlyLimit: limit);
    notifyListeners();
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

  bool get isLoaded => _loaded;

  Future<void> _loadAutoFlag() async {
    final settings = CloudSettings.instance;
    final ok = await settings.ensureLoaded();
    final stored = settings.getBool(SettingKeys.autoBudget);
    if (stored == null && !ok) return; // nothing to go on yet
    final next = stored ?? true;
    if (ok == _loaded && next == _autoBudget) return;
    _autoBudget = next;
    _loaded = ok;
    notifyListeners();
  }

  Future<void> setAutoBudgetEnabled(bool enabled) async {
    if (_autoBudget == enabled) return;
    _autoBudget = enabled;
    notifyListeners();
    await CloudSettings.instance.set(SettingKeys.autoBudget, enabled);
  }

  /// Recomputes the monthly limit from income and savings. Only acts
  /// when auto-budget is ON and income is actually set (> 0), so a
  /// fresh install keeps its limit until the user records an income.
  /// Called by the provider binder in main.dart on every income /
  /// savings change — and once at startup.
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
    _settingsSub?.cancel();
    super.dispose();
  }
}
