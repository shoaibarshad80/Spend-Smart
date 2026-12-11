import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/services/supabase_service.dart';
import '../../core/services/sync_queue.dart';
import '../../models/expense.dart';

/// Mirrors the expense list to the Supabase `expenses` table.
/// Every method is a no-op (and never throws) when Supabase is not
/// configured, so the provider can call it fire-and-forget.
class ExpenseRepository {
  static const _table = 'expenses';

  SupabaseClient? get _client => SupabaseService.instance.client;

  /// The signed-in user's id (null until someone logs in). Every row is
  /// tagged with it and every query filters by it — the per-user RLS
  /// policies in supabase/schema.sql enforce the same rule server-side.
  String? get _uid => _client?.auth.currentUser?.id;

  /// Loads all expenses, newest first. Empty list when not configured
  /// or nobody is signed in.
  Future<List<Expense>> loadAll() async {
    final client = _client;
    final uid = _uid;
    if (client == null || uid == null) return const [];
    try {
      final rows = await client
          .from(_table)
          .select()
          .eq('user_id', uid)
          .order('date', ascending: false);
      return rows.map(_fromRow).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> upsert(Expense e) async {
    final client = _client;
    final uid = _uid;
    if (client == null) {
      // Backend not reachable yet — remember the write for later.
      SyncQueue.instance.enqueueUpsert(_table, _toRow(e, uid));
      return;
    }
    if (uid == null) return; // signed out — nothing to sync to
    try {
      await client.from(_table).upsert(_toRow(e, uid));
    } catch (_) {
      SyncQueue.instance.enqueueUpsert(_table, _toRow(e, uid));
    }
  }

  Future<void> delete(String id) async {
    final client = _client;
    if (client == null) {
      SyncQueue.instance.enqueueDelete(_table, id);
      return;
    }
    final uid = _uid;
    if (uid == null) return; // signed out — nothing to sync to
    try {
      await client.from(_table).delete().eq('id', id).eq('user_id', uid);
    } catch (_) {
      SyncQueue.instance.enqueueDelete(_table, id);
    }
  }

  Map<String, dynamic> _toRow(Expense e, String? uid) => {
    'id': e.id,
    if (uid != null) 'user_id': uid,
    'title': e.title,
    'amount': e.amount,
    'category_id': e.categoryId,
    'date': e.date.toUtc().toIso8601String(),
    'note': e.note,
  };

  Expense _fromRow(Map<String, dynamic> row) => Expense(
    id: row['id'] as String,
    title: row['title'] as String,
    amount: (row['amount'] as num).toDouble(),
    categoryId: row['category_id'] as String,
    date: DateTime.parse(row['date'] as String).toLocal(),
    note: row['note'] as String?,
  );
}
