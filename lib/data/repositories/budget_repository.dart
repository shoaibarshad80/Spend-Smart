import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/services/supabase_service.dart';
import '../../core/services/sync_queue.dart';

/// Mirrors the monthly budget to the single-row Supabase `budgets` table.
/// No-op (and never throws) when Supabase is not configured.
class BudgetRepository {
  static const _table = 'budgets';

  SupabaseClient? get _client => SupabaseService.instance.client;

  /// The signed-in user's id (null until someone logs in). Every user
  /// gets their own budget row (same `id`, different `user_id`) — the
  /// per-user RLS policies in supabase/schema.sql enforce it.
  String? get _uid => _client?.auth.currentUser?.id;

  /// Returns the stored monthly limit, or null when not configured /
  /// not signed in / no row exists yet (the provider then keeps its
  /// sample value).
  Future<double?> loadMonthlyLimit() async {
    final client = _client;
    final uid = _uid;
    if (client == null || uid == null) return null;
    try {
      final rows = await client
          .from(_table)
          .select()
          .eq('id', 1)
          .eq('user_id', uid)
          .limit(1);
      if (rows.isEmpty) return null;
      return (rows.first['monthly_limit'] as num).toDouble();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveMonthlyLimit(double limit) async {
    final client = _client;
    final uid = _uid;
    if (client == null) {
      // Backend not reachable yet — remember the write for later.
      SyncQueue.instance.enqueueUpsert(_table, _toRow(limit, uid));
      return;
    }
    if (uid == null) return; // signed out — nothing to sync to
    try {
      await client.from(_table).upsert(_toRow(limit, uid));
    } catch (_) {
      SyncQueue.instance.enqueueUpsert(_table, _toRow(limit, uid));
    }
  }

  Map<String, dynamic> _toRow(double limit, String? uid) => {
    'id': 1,
    if (uid != null) 'user_id': uid,
    'monthly_limit': limit,
  };
}
