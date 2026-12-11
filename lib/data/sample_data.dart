import 'package:flutter/material.dart';
import '../models/category.dart';
import '../core/theme/app_colors.dart';

/// App configuration (NOT data). Single source of truth.
///
/// Every piece of mock/demo data was removed on purpose: expenses,
/// goals, notifications, the profile and the budget all start EMPTY
/// (or 0) until the real user creates them — locally or through the
/// Supabase cloud sync. The only thing left here is the expense
/// category list the UI needs to tag records.
class SampleData {
  SampleData._();

  // ============================================================
  // CATEGORIES (9 — IDs stable)
  // 'savings' exists for goal-contribution records (IDs stay stable;
  // existing ids untouched).
  // ============================================================
  static const List<Category> categories = [
    Category(id: 'food', name: 'Food & Dining', icon: Icons.restaurant_rounded, color: AppColors.catFood),
    Category(id: 'transport', name: 'Transport', icon: Icons.directions_bus_rounded, color: AppColors.catTransport),
    Category(id: 'groceries', name: 'Groceries', icon: Icons.shopping_cart_rounded, color: AppColors.catGroceries),
    Category(id: 'entertainment', name: 'Entertainment', icon: Icons.movie_rounded, color: AppColors.catEntertainment),
    Category(id: 'bills', name: 'Bills', icon: Icons.receipt_long_rounded, color: AppColors.catBills),
    Category(id: 'internet', name: 'Internet', icon: Icons.wifi_rounded, color: AppColors.catInternet),
    Category(id: 'shopping', name: 'Shopping', icon: Icons.shopping_bag_rounded, color: AppColors.catShopping),
    // 'savings' added — goal contributions are recorded with it so they
    // show in history and deduct from the budget (see
    // core/services/savings_ledger.dart). Placed BEFORE 'others' so the
    // unknown-id fallback (categories.last) still lands on Others.
    Category(id: 'savings', name: 'Savings', icon: Icons.savings_rounded, color: AppColors.mint),
    Category(id: 'others', name: 'Others', icon: Icons.category_rounded, color: AppColors.catOthers),
  ];

  static Category categoryById(String id) =>
      categories.firstWhere((c) => c.id == id, orElse: () => categories.last);
}
