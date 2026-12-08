import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/app_notification.dart';
import '../../providers/budget_provider.dart';
import '../../providers/expense_provider.dart';
import '../../providers/goal_provider.dart';
import '../../providers/notif_prefs_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/savings_provider.dart';

/// SmartAlerts — turns the notification system from a static sample
/// list into a LIVE engine that watches the providers and pushes real
/// notifications when meaningful things happen:
///
///   1. BUDGET   — spending crosses 50% / 80% / 100% of the monthly
///                 limit (one alert per threshold per month)
///   2. SAVINGS  — weekly reminder while the planned monthly savings
///                 are still pending (tracked via the 'savings'
///                 expenses recorded by SavingsLedger, so a week with
///                 enough contributions stays silent)
///   3. GOALS    — milestone crossings (25 / 50 / 75%) and goal
///                 completion achievements
///
/// Every rule is deduplicated through a SharedPreferences stamp, so a
/// notification fires ONCE per period no matter how often the
/// providers notify. Toggles live in NotifPrefsProvider (Settings →
/// Notification Preferences).
///
/// Bound ONCE from main.dart (_ProviderLinks) — providers are app-wide
/// singletons, so plain references + addListener are enough.
class SmartAlerts {
  SmartAlerts._();

  static final SmartAlerts instance = SmartAlerts._();

  ExpenseProvider? _expenses;
  BudgetProvider? _budget;
  GoalProvider? _goals;
  SavingsProvider? _savings;
  NotificationProvider? _notifications;
  NotifPrefsProvider? _prefs;

  /// Coalesces bursts of provider updates into one evaluation.
  bool _scheduled = false;

  /// Called once from main.dart after all providers exist.
  void bind({
    required ExpenseProvider expenses,
    required BudgetProvider budget,
    required GoalProvider goals,
    required SavingsProvider savings,
    required NotificationProvider notifications,
    required NotifPrefsProvider prefs,
  }) {
    _expenses = expenses;
    _budget = budget;
    _goals = goals;
    _savings = savings;
    _notifications = notifications;
    _prefs = prefs;

    void onChanged() => _schedule();
    expenses.addListener(onChanged);
    goals.addListener(onChanged);
    savings.addListener(onChanged);

    // Startup pass — catches thresholds already crossed this month and
    // records initial goal progress (first observation never alerts).
    _schedule();
  }

  /// Debounced evaluation — 1.5s after the last provider event.
  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    Future.delayed(const Duration(milliseconds: 1500), () {
      _scheduled = false;
      evaluate();
    });
  }

  /// Runs every rule. Safe to call any time — each rule is guarded by
  /// its own toggle + dedupe stamp.
  Future<void> evaluate() async {
    await _evaluateBudget();
    await _evaluateSavingsReminder();
    await _evaluateGoals();
  }

  // ═════════════════════════════════════════════════════════════════
  // Rule 1 — budget thresholds (50% / 80% / 100%).
  // ═════════════════════════════════════════════════════════════════
  Future<void> _evaluateBudget() async {
    final b = _budget, e = _expenses, n = _notifications, p = _prefs;
    if (b == null || e == null || n == null || p == null) return;
    final limit = b.monthlyLimit;
    if (limit <= 0) return;
    final now = DateTime.now();
    final monthStamp = '${now.year}-${now.month}';
    final spent = e.totalSpent;
    final used = spent / limit;

    if (used >= 1.0 && p.budgetAlerts) {
      if (await _oncePer('budget100-$monthStamp', monthStamp)) {
        n.push(
          NotificationType.alert,
          title: 'Budget used up',
          body:
              'You have spent ${Formatters.money(spent)} — your full ${Formatters.money(limit)} monthly budget is gone. Time to slow down.',
          icon: Icons.error_outline_rounded,
          color: AppColors.danger,
        );
      }
    } else if (used >= 0.8 && p.budgetAlerts) {
      if (await _oncePer('budget80-$monthStamp', monthStamp)) {
        n.push(
          NotificationType.alert,
          title: '80% of budget spent',
          body:
              'Only ${Formatters.money(limit - spent)} is left of this month\u2019s budget. A few careful days will get you through.',
          icon: Icons.warning_amber_rounded,
          color: AppColors.warning,
        );
      }
    } else if (used >= 0.5 && p.budgetAlerts) {
      if (await _oncePer('budget50-$monthStamp', monthStamp)) {
        n.push(
          NotificationType.suggestion,
          title: 'Half of your budget is used',
          body:
              'You have spent ${Formatters.money(spent)} of ${Formatters.money(limit)} this month. Check Analytics to see where it goes.',
          icon: Icons.pie_chart_outline_rounded,
          color: AppColors.primaryIndigo,
        );
      }
    }
  }

  // ═════════════════════════════════════════════════════════════════
  // Rule 2 — savings reminder (weekly while the plan is unmet).
  // ═════════════════════════════════════════════════════════════════
  Future<void> _evaluateSavingsReminder() async {
    final s = _savings, e = _expenses, n = _notifications, p = _prefs;
    if (s == null || e == null || n == null || p == null) return;
    if (!p.savingsReminders) return;
    if (!s.enabled) return;
    final plan = s.monthlyAmount;
    if (plan <= 0) return;
    final now = DateTime.now();
    // Contributions recorded through SavingsLedger carry the
    // 'savings' category — summing them shows real progress.
    final savedThisMonth = e.expenses
        .where(
          (x) =>
              x.categoryId == 'savings' &&
              x.date.year == now.year &&
              x.date.month == now.month,
        )
        .fold(0.0, (sum, x) => sum + x.amount);
    if (savedThisMonth >= plan) return;
    final weekStamp = _weekStamp(now);
    if (await _oncePer('savrem-$weekStamp', weekStamp)) {
      n.push(
        NotificationType.reminder,
        title: 'Savings reminder',
        body:
            'You planned to save ${Formatters.money(plan)} this month — ${Formatters.money(savedThisMonth)} done so far. Add money to a goal to stay on track.',
        icon: Icons.savings_rounded,
        color: AppColors.mint,
      );
    }
  }

  // ═════════════════════════════════════════════════════════════════
  // Rule 3 — goal milestones (25/50/75%) and completion.
  // ═════════════════════════════════════════════════════════════════
  final Map<String, double> _lastProgress = {};

  Future<void> _evaluateGoals() async {
    final g = _goals, n = _notifications, p = _prefs;
    if (g == null || n == null || p == null) return;
    if (!p.goalUpdates) return;
    for (final goal in g.goals) {
      final pct = goal.progressPercent;
      final prev = _lastProgress[goal.id];
      _lastProgress[goal.id] = pct;
      // First observation this session — record baseline only.
      if (prev == null) continue;

      if (goal.isComplete && prev < 1.0) {
        if (await _oncePer('goaldone-${goal.id}', 'done')) {
          n.push(
            NotificationType.achievement,
            title: 'Goal achieved!',
            body:
                '"${goal.name}" is fully funded — ${Formatters.money(goal.savedAmount)} saved. Time to celebrate!',
            icon: Icons.emoji_events_rounded,
            color: AppColors.mint,
          );
        }
        continue;
      }

      for (final t in const [0.25, 0.50, 0.75]) {
        if (prev < t && pct >= t) {
          if (await _oncePer('goalms-${goal.id}-${(t * 100).round()}', 'hit')) {
            n.push(
              NotificationType.achievement,
              title: '${(t * 100).round()}% of "${goal.name}" saved',
              body:
                  'Nice pace — ${Formatters.money(goal.savedAmount)} of ${Formatters.money(goal.targetAmount)}. Keep it up!',
              icon: Icons.trending_up_rounded,
              color: AppColors.primaryIndigo,
            );
          }
        }
      }
    }
  }

  // ═════════════════════════════════════════════════════════════════
  // Dedupe helper — returns true only the FIRST time a given key is
  // seen with a new period stamp (month / week / one-time).
  // ═════════════════════════════════════════════════════════════════
  Future<bool> _oncePer(String key, String periodStamp) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final k = 'spendsmart.alert.$key';
      if (prefs.getString(k) == periodStamp) return false;
      await prefs.setString(k, periodStamp);
      return true;
    } catch (_) {
      // Preferences unavailable — fire the alert anyway (better one
      // duplicate than a silently broken reminder system).
      return true;
    }
  }

  /// ISO-ish week stamp (same scheme as ExpenseProvider._weekKey).
  String _weekStamp(DateTime d) {
    final firstJan = DateTime(d.year, 1, 1);
    final dayOfYear = d.difference(firstJan).inDays + 1;
    final week = ((dayOfYear - 1) / 7).floor() + 1;
    return '${d.year}-W$week';
  }
}
