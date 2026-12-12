import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/services/supabase_service.dart';
import '../../core/services/sync_queue.dart';
import '../../models/goal.dart';

/// Mirrors the savings goals to the Supabase `goals` table.
/// The IconData is stored as its numeric codepoint (MaterialIcons).
/// No-op (and never throws) when Supabase is not configured.
class GoalRepository {
  static const _table = 'goals';

  SupabaseClient? get _client => SupabaseService.instance.client;

  /// The signed-in user's id (null until someone logs in). Every row is
  /// tagged with it and every query filters by it — the per-user RLS
  /// policies in supabase/schema.sql enforce the same rule server-side.
  String? get _uid => _client?.auth.currentUser?.id;

  /// Loads all goals, oldest insert first (stable list order). Empty
  /// list when not configured or nobody is signed in.
  Future<List<Goal>> loadAll() async {
    final client = _client;
    final uid = _uid;
    if (client == null || uid == null) return const [];
    try {
      final rows = await client
          .from(_table)
          .select()
          .eq('user_id', uid)
          .order('created_at', ascending: true);
      return rows.map(_fromRow).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> upsert(Goal g) async {
    final client = _client;
    final uid = _uid;
    if (client == null) {
      // Backend not reachable yet — remember the write for later.
      SyncQueue.instance.enqueueUpsert(_table, _toRow(g, uid));
      return;
    }
    if (uid == null) return; // signed out — nothing to sync to
    try {
      await client.from(_table).upsert(_toRow(g, uid));
    } catch (_) {
      SyncQueue.instance.enqueueUpsert(_table, _toRow(g, uid));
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

  Map<String, dynamic> _toRow(Goal g, String? uid) => {
    'id': g.id,
    if (uid != null) 'user_id': uid,
    'name': g.name,
    'icon_codepoint': g.icon.codePoint,
    'target_amount': g.targetAmount,
    'saved_amount': g.savedAmount,
    'monthly_saving': g.monthlySaving,
    'target_date': g.targetDate.toUtc().toIso8601String(),
  };

  Goal _fromRow(Map<String, dynamic> row) => Goal(
    id: row['id'] as String,
    name: row['name'] as String,
    icon: _iconFromCodePoint((row['icon_codepoint'] as num).toInt()),
    targetAmount: (row['target_amount'] as num).toDouble(),
    savedAmount: (row['saved_amount'] as num).toDouble(),
    monthlySaving: (row['monthly_saving'] as num).toDouble(),
    targetDate: DateTime.parse(row['target_date'] as String).toLocal(),
  );

  // Constant icon lookup keeps Flutter's icon tree-shaker intact.
  static IconData _iconFromCodePoint(int codePoint) {
    for (final icon in _knownIcons) {
      if (icon.codePoint == codePoint) return icon;
    }
    return Icons.savings_rounded;
  }

  static const _knownIcons = <IconData>[
    Icons.laptop_mac_rounded,
    Icons.flight_takeoff_rounded,
    Icons.health_and_safety_rounded,
    Icons.smartphone_rounded,
    Icons.savings_rounded,
    Icons.school_rounded,
    Icons.directions_car_rounded,
    Icons.home_rounded,
    Icons.flag_rounded,
  ];
}
