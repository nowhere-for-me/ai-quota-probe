import 'package:sqflite/sqflite.dart';

import '../core/models.dart';
import 'repo.dart';

export 'repo.dart' show Repo, SnapshotPoint;

/// 所有读写都走这里；UI 不直接碰 SQL。
class Repository implements Repo {
  Repository(this.db);

  final Database db;

  // ---------- 账号 ----------

  @override
  Future<List<Account>> accounts({bool onlyEnabled = false}) async {
    final rows = await db.query(
      'account',
      where: onlyEnabled ? 'enabled = 1' : null,
      orderBy: 'sort_index ASC, label ASC',
    );
    return rows.map(Account.fromMap).toList();
  }

  @override
  Future<Account?> account(String id) async {
    final rows = await db.query('account', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Account.fromMap(rows.first);
  }

  @override
  Future<void> saveAccount(Account a) async {
    // SQLite REPLACE deletes the old parent and cascades to quota_window.
    // Updating refresh status must retain the windows that own our history UI.
    await db.transaction((txn) async {
      final values = a.toMap();
      final count = await txn.update('account', values, where: 'id = ?', whereArgs: [a.id]);
      if (count == 0) await txn.insert('account', values);
    });
  }

  @override
  Future<void> deleteAccount(String id) async {
    // 外键 + ON DELETE CASCADE 会带走它的窗口。
    await db.delete('account', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<bool> hasAccount({
    required String platform,
    required String label,
  }) async {
    final rows = await db.query(
      'account',
      where: 'platform = ? AND label = ?',
      whereArgs: [platform, label],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  // ---------- 额度窗口 ----------

  @override
  Future<void> replaceWindows(String accountId, List<QuotaWindow> windows) async {
    await db.transaction((txn) async {
      await txn.delete('quota_window', where: 'account_id = ?', whereArgs: [accountId]);
      for (final w in windows) {
        await txn.insert('quota_window', w.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  @override
  Future<List<QuotaWindow>> windows(String accountId) async {
    final rows = await db.query('quota_window',
        where: 'account_id = ?', whereArgs: [accountId]);
    return rows.map(QuotaWindow.fromMap).toList();
  }

  @override
  Future<List<QuotaWindow>> allWindows() async {
    final rows = await db.query('quota_window');
    return rows.map(QuotaWindow.fromMap).toList();
  }

  // ---------- 历史 ----------

  /// 同一个窗口 5 分钟内重复写入直接丢弃，避免下拉连点堆数据。
  @override
  Future<void> appendSnapshot(String windowId, double value, {int? at}) async {
    final now = at ?? DateTime.now().millisecondsSinceEpoch;
    final last = await db.query('snapshot',
        where: 'window_id = ?',
        whereArgs: [windowId],
        orderBy: 'fetched_at DESC',
        limit: 1);
    if (last.isNotEmpty) {
      final prevAt = last.first['fetched_at'] as int;
      if (now - prevAt < const Duration(minutes: 5).inMilliseconds) return;
    }
    await db.insert('snapshot', {
      'window_id': windowId,
      'value': value,
      'fetched_at': now,
    });
  }

  @override
  Future<List<SnapshotPoint>> history(String windowId, {int days = 30}) async {
    final from = DateTime.now()
        .subtract(Duration(days: days))
        .millisecondsSinceEpoch;
    final rows = await db.query('snapshot',
        where: 'window_id = ? AND fetched_at >= ?',
        whereArgs: [windowId, from],
        orderBy: 'fetched_at ASC');
    return rows
        .map((r) => SnapshotPoint(
              r['fetched_at'] as int,
              (r['value'] as num).toDouble(),
            ))
        .toList();
  }

  @override
  Future<int> pruneSnapshots({int days = 30}) async {
    final cutoff =
        DateTime.now().subtract(Duration(days: days)).millisecondsSinceEpoch;
    return db.delete('snapshot', where: 'fetched_at < ?', whereArgs: [cutoff]);
  }

  // ---------- 签到记录 ----------

  @override
  Future<void> saveCheckinRun(CheckinRun run) async {
    await db.insert('checkin_run', run.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<List<CheckinRun>> recentCheckins({int limit = 50}) async {
    final rows = await db.query('checkin_run',
        orderBy: 'started_at DESC', limit: limit);
    return rows.map(CheckinRun.fromMap).toList();
  }

  @override
  Future<CheckinRun?> lastCheckinToday(String accountId) async {
    final start = DateTime.now();
    final dayStart = DateTime(start.year, start.month, start.day)
        .millisecondsSinceEpoch;
    final rows = await db.query('checkin_run',
        where: 'account_id = ? AND started_at >= ?',
        whereArgs: [accountId, dayStart],
        orderBy: 'started_at DESC',
        limit: 1);
    return rows.isEmpty ? null : CheckinRun.fromMap(rows.first);
  }

  // ---------- 设置 ----------

  @override
  Future<String?> setting(String key) async {
    final rows = await db.query('settings',
        where: 'key = ?', whereArgs: [key], limit: 1);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  @override
  Future<void> setSetting(String key, String value) async {
    await db.insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<Map<String, String>> allSettings() async {
    final rows = await db.query('settings');
    return {for (final r in rows) r['key'] as String: r['value'] as String};
  }
}