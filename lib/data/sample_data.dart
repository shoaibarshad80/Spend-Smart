import 'package:flutter/material.dart';
import '../models/category.dart';
import '../models/expense.dart';
import '../models/goal.dart';
import '../models/budget.dart';
import '../models/app_notification.dart';
import '../models/user_profile.dart';
import '../core/theme/app_colors.dart';

/// ALL DEMO DATA LIVES HERE. Single source of truth.
/// To customize: edit the constants below — every screen reads from these.
class SampleData {
  SampleData._();

  // ============================================================
  // USER (local, no auth)
  // ============================================================
  // Starts blank on purpose — the real profile comes from the Supabase
  // `profiles` table when configured, or from what the user fills in.
  static const UserProfile user = UserProfile(fullName: '', email: '');

  // ============================================================
  // BUDGET (monthly limit)
  // ============================================================
  static const Budget budget = Budget(monthlyLimit: 25000);

  // ============================================================
  // CATEGORIES (8 — IDs stable)
  // UPDATED: now 9 — 'savings' joined for goal-contribution records
  // (IDs stay stable; existing ids untouched).
  // ============================================================
  static const List<Category> categories = [
    Category(id: 'food', name: 'Food & Dining', icon: Icons.restaurant_rounded, color: AppColors.catFood),
    Category(id: 'transport', name: 'Transport', icon: Icons.directions_bus_rounded, color: AppColors.catTransport),
    Category(id: 'groceries', name: 'Groceries', icon: Icons.shopping_cart_rounded, color: AppColors.catGroceries),
    Category(id: 'entertainment', name: 'Entertainment', icon: Icons.movie_rounded, color: AppColors.catEntertainment),
    Category(id: 'bills', name: 'Bills', icon: Icons.receipt_long_rounded, color: AppColors.catBills),
    Category(id: 'internet', name: 'Internet', icon: Icons.wifi_rounded, color: AppColors.catInternet),
    Category(id: 'shopping', name: 'Shopping', icon: Icons.shopping_bag_rounded, color: AppColors.catShopping),
    // UPDATED: 'savings' category added — goal contributions are recorded
    // with it so they show in history and deduct from the budget (see
    // core/services/savings_ledger.dart). Placed BEFORE 'others' so the
    // unknown-id fallback (categories.last) still lands on Others.
    Category(id: 'savings', name: 'Savings', icon: Icons.savings_rounded, color: AppColors.mint),
    Category(id: 'others', name: 'Others', icon: Icons.category_rounded, color: AppColors.catOthers),
  ];

  static Category categoryById(String id) =>
      categories.firstWhere((c) => c.id == id, orElse: () => categories.last);

  // ============================================================
  // SAMPLE EXPENSES — October 2026
  // ============================================================
  // Emptied on purpose: no mock records anymore. The list fills from
  // the Supabase `expenses` table once configured, otherwise from what
  // the user adds. Every screen already handles the empty state.
  static final List<Expense> expenses = [];

  // ============================================================
  // SAVINGS GOALS (4)
  // ============================================================
  // Emptied on purpose — real goals come from the Supabase `goals`
  // table when configured, or from goals the user creates.
  static final List<Goal> goals = [];

  // ============================================================
  // NOTIFICATIONS (sample)
  // ============================================================
  // Emptied on purpose — notifications now start clean and come from
  // the Supabase `notifications` table once configured.
  static final List<AppNotification> notifications = [];
}
