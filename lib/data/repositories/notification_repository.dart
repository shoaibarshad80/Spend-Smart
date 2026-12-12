import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/services/supabase_service.dart';
import '../../core/services/sync_queue.dart';
import '../../models/app_notification.dart';

/// Mirrors notifications (and their read state) to the Supabase
/// `notifications` table. IconData and Color are stored as their
/// numeric codepoint / value. No-op (and never throws) when Supabase
/// is not configured.
class NotificationRepository {
  static const _table = 'notifications';

  SupabaseClient? get _client => SupabaseService.instance.client;

  /// The signed-in user's id (null until someone logs in). Every row is
  /// tagged with it and every query filters by it — the per-user RLS
  /// policies in supabase/schema.sql enforce the same rule server-side.
  String? get _uid => _client?.auth.currentUser?.id;

  /// Loads all notifications, newest first. Empty list when not
  /// configured or nobody is signed in.
  Future<List<AppNotification>> loadAll() async {
    final client = _client;
    final uid = _uid;
    if (client == null || uid == null) return const [];
    try {
      final rows = await client
          .from(_table)
          .select()
          .eq('user_id', uid)
          .order('created_at', ascending: false);
      return rows.map(_fromRow).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> upsert(AppNotification n) async {
    final client = _client;
    final uid = _uid;
    if (client == null) {
      // Backend not reachable yet — remember the write for later.
      SyncQueue.instance.enqueueUpsert(_table, _toRow(n, uid));
      return;
    }
    if (uid == null) return; // signed out — nothing to sync to
    try {
      await client.from(_table).upsert(_toRow(n, uid));
    } catch (_) {
      SyncQueue.instance.enqueueUpsert(_table, _toRow(n, uid));
    }
  }

  /// Marks one notification read by id.
  Future<void> markRead(String id) async {
    final client = _client;
    if (client == null) {
      SyncQueue.instance.enqueueUpdate(_table, id, {'is_read': true});
      return;
    }
    final uid = _uid;
    if (uid == null) return; // signed out — nothing to sync to
    try {
      await client
          .from(_table)
          .update({'is_read': true})
          .eq('id', id)
          .eq('user_id', uid);
    } catch (_) {
      SyncQueue.instance.enqueueUpdate(_table, id, {'is_read': true});
    }
  }

  /// Marks every stored notification read in one statement.
  Future<void> markAllRead() async {
    final client = _client;
    if (client == null) {
      SyncQueue.instance.enqueueUpdateWhere(_table, 'is_read', false, {
        'is_read': true,
      });
      return;
    }
    final uid = _uid;
    if (uid == null) return; // signed out — nothing to sync to
    try {
      await client
          .from(_table)
          .update({'is_read': true})
          .eq('is_read', false)
          .eq('user_id', uid);
    } catch (_) {
      SyncQueue.instance.enqueueUpdateWhere(_table, 'is_read', false, {
        'is_read': true,
      });
    }
  }

  Map<String, dynamic> _toRow(AppNotification n, String? uid) => {
    'id': n.id,
    if (uid != null) 'user_id': uid,
    'type': n.type.name,
    'title': n.title,
    'body': n.body,
    'time_ago': n.timeAgo,
    'icon_codepoint': n.icon.codePoint,
    'color_value': n.color.toARGB32(),
    'is_read': n.isRead,
  };

  AppNotification _fromRow(Map<String, dynamic> row) => AppNotification(
    id: row['id'] as String,
    type: NotificationType.values.firstWhere(
      (t) => t.name == row['type'],
      orElse: () => NotificationType.alert,
    ),
    title: row['title'] as String,
    body: row['body'] as String? ?? '',
    timeAgo: row['time_ago'] as String? ?? '',
    icon: _iconFromCodePoint((row['icon_codepoint'] as num).toInt()),
    color: Color((row['color_value'] as num).toInt()),
    isRead: row['is_read'] as bool? ?? false,
  );

  // Constant icon lookup keeps Flutter's icon tree-shaker intact.
  static IconData _iconFromCodePoint(int codePoint) {
    for (final icon in _knownIcons) {
      if (icon.codePoint == codePoint) return icon;
    }
    return Icons.notifications_rounded;
  }

  static const _knownIcons = <IconData>[
    Icons.error_outline_rounded,
    Icons.warning_amber_rounded,
    Icons.pie_chart_outline_rounded,
    Icons.savings_rounded,
    Icons.emoji_events_rounded,
    Icons.trending_up_rounded,
    Icons.notifications_rounded,
  ];
}
