import 'dart:async';

import 'package:flutter/foundation.dart';
import '../models/goal.dart';
import '../core/services/supabase_service.dart';
import '../data/repositories/goal_repository.dart';

class GoalProvider extends ChangeNotifier {
  GoalProvider() {
    _loadFromSupabase();
    _listenRemote();
  }

  // No mock goals — the list starts empty and fills from what the user
  // creates (or the Supabase `goals` table when configured).
  List<Goal> _goals = <Goal>[];

  List<Goal> get goals => List.unmodifiable(_goals);

  // ---------- Supabase sync ----------
  final GoalRepository _repo = GoalRepository();

  /// Replaces the sample goals with cloud rows once Supabase is ready.
  /// An empty cloud table keeps the built-in sample goals.
  Future<void> _loadFromSupabase() async {
    if (!SupabaseService.instance.isReady) return;
    final rows = await _repo.loadAll();
    if (rows.isNotEmpty) {
      _goals = rows;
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
        .where((table) => table == 'goals')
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

  Goal? byId(String id) {
    for (final g in _goals) {
      if (g.id == id) return g;
    }
    return null;
  }

  void addGoal(Goal g) {
    _goals.insert(0, g);
    unawaited(_repo.upsert(g));
    notifyListeners();
  }

  /// Adds money to a goal. Returns the new savedAmount.
  double addToGoal(String id, double amount) {
    final i = _goals.indexWhere((g) => g.id == id);
    if (i < 0) return 0;
    final updated = _goals[i].copyWith(
      savedAmount: _goals[i].savedAmount + amount,
    );
    _goals[i] = updated;
    unawaited(_repo.upsert(updated));
    notifyListeners();
    return updated.savedAmount;
  }

  /// Deletes a goal by id. Used by the swipe-to-delete feature on the
  /// Savings Goals screen. The deletion is permanent — saved money is
  /// treated as "spent" outside the app's tracking — so the UI confirms
  /// via a dialog before calling this method.
  void deleteGoal(String id) {
    _goals.removeWhere((g) => g.id == id);
    unawaited(_repo.delete(id));
    notifyListeners();
  }

  /// Updates a goal's full state — used by the edit-goal flow.
  void updateGoal(Goal updated) {
    final i = _goals.indexWhere((g) => g.id == updated.id);
    if (i >= 0) {
      _goals[i] = updated;
      unawaited(_repo.upsert(updated));
      notifyListeners();
    }
  }

  double get totalSaved =>
      _goals.fold(0.0, (s, g) => s + g.savedAmount);
  double get totalTarget =>
      _goals.fold(0.0, (s, g) => s + g.targetAmount);

  /// Overall progress across all goals (total saved / total target).
  /// 0 if no goals exist. Used by the overview hero card on the goals page.
  double get overallProgress =>
      totalTarget == 0 ? 0 : (totalSaved / totalTarget).clamp(0.0, 1.0);

  @override
  void dispose() {
    _remoteSub?.cancel();
    _reloadDebounce?.cancel();
    super.dispose();
  }
}
