import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/services/supabase_service.dart';
import '../../core/services/sync_queue.dart';
import '../../models/income_entry.dart';

/// Job income + one-off earnings loaded together from Supabase.
class IncomeSnapshot {
  final double jobIncome;
  final List<IncomeEntry> earnings;

  const IncomeSnapshot({required this.jobIncome, required this.earnings});
}

/// Mirrors income data to the Supabase `income_entries` table.
/// The job salary lives in one row of type 'job' (id `job-monthly`);
/// one-off earnings are normal rows of type 'other'.
/// No-op (and never throws) when Supabase is not configured.
class IncomeRepository {
  static const _table = 'income_entries';
  static const _kJobRowId = 'job-monthly';

  SupabaseClient? get _client => SupabaseService.instance.client;

  /// The signed-in user's id (null until someone logs in). Every row is
  /// tagged with it and every query filters by it — the per-user RLS
  /// policies in supabase/schema.sql enforce the same rule server-side.
  String? get _uid => _client?.auth.currentUser?.id;

  /// Returns null when not configured / not signed in / the table is
  /// empty — the provider then keeps its sample / prefs data.
  Future<IncomeSnapshot?> loadAll() async {
    final client = _client;
    final uid = _uid;
    if (client == null || uid == null) return null;
    try {
      final rows = await client
          .from(_table)
          .select()
          .eq('user_id', uid)
          .order('date', ascending: false);
      double job = 0;
      final earnings = <IncomeEntry>[];
      for (final row in rows) {
        final entry = _fromRow(row);
        if (entry.type == IncomeType.job) {
          job = entry.amount;
        } else {
          earnings.add(entry);
        }
      }
      if (job == 0 && earnings.isEmpty) return null;
      return IncomeSnapshot(jobIncome: job, earnings: earnings);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveJobIncome(double value) async {
    final client = _client;
    final uid = _uid;
    if (client == null) {
      // Backend not reachable yet — remember the write for later.
      SyncQueue.instance.enqueueUpsert(_table, _toJobRow(value, uid));
      return;
    }
    if (uid == null) return; // signed out — nothing to sync to
    try {
      await client.from(_table).upsert(_toJobRow(value, uid));
    } catch (_) {
      SyncQueue.instance.enqueueUpsert(_table, _toJobRow(value, uid));
    }
  }

  Future<void> upsert(IncomeEntry e) async {
    final client = _client;
    final uid = _uid;
    if (client == null) {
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
      if (id != _kJobRowId) SyncQueue.instance.enqueueDelete(_table, id);
      return;
    }
    if (id == _kJobRowId) return; // job row is managed via saveJobIncome
    final uid = _uid;
    if (uid == null) return; // signed out — nothing to sync to
    try {
      await client.from(_table).delete().eq('id', id).eq('user_id', uid);
    } catch (_) {
      SyncQueue.instance.enqueueDelete(_table, id);
    }
  }

  Map<String, dynamic> _toJobRow(double value, String? uid) => {
    'id': _kJobRowId,
    if (uid != null) 'user_id': uid,
    'source': 'Job salary',
    'amount': value,
    'date': DateTime.now().toUtc().toIso8601String(),
    'type': 'job',
  };

  Map<String, dynamic> _toRow(IncomeEntry e, String? uid) => {
    'id': e.id,
    if (uid != null) 'user_id': uid,
    'source': e.source,
    'amount': e.amount,
    'date': e.date.toUtc().toIso8601String(),
    'type': e.type.name,
  };

  IncomeEntry _fromRow(Map<String, dynamic> row) => IncomeEntry(
    id: row['id'] as String,
    source: row['source'] as String,
    amount: (row['amount'] as num).toDouble(),
    date: DateTime.parse(row['date'] as String).toLocal(),
    type: IncomeType.values.firstWhere(
      (t) => t.name == row['type'],
      orElse: () => IncomeType.other,
    ),
  );
}
