import '../core/models.dart';
import 'repo.dart';

/// 全内存实现：测试用，也可作为「无数据库」的降级路径。
class MemoryRepo implements Repo {
  final Map<String, Account> _accounts = {};
  final Map<String, List<QuotaWindow>> _windows = {};
  final Map<String, List<SnapshotPoint>> _snapshots = {};
  final Map<String, CheckinRun> _runs = {};
  final Map<String, String> _settings = {};

  @override
  Future<List<Account>> accounts({bool onlyEnabled = false}) async {
    final list = _accounts.values
        .where((a) => !onlyEnabled || a.enabled)
        .toList()
      ..sort((a, b) {
        final s = a.sortIndex.compareTo(b.sortIndex);
        return s != 0 ? s : a.label.compareTo(b.label);
      });
    return list;
  }

  @override
  Future<Account?> account(String id) async => _accounts[id];

  @override
  Future<void> saveAccount(Account a) async => _accounts[a.id] = a;

  @override
  Future<void> deleteAccount(String id) async {
    _accounts.remove(id);
    _windows.remove(id);
    _runs.removeWhere((_, r) => r.accountId == id);
  }

  @override
  Future<bool> hasAccount({required String platform, required String label}) async =>
      _accounts.values.any((a) => a.platform == platform && a.label == label);

  @override
  Future<void> replaceWindows(String accountId, List<QuotaWindow> windows) async {
    _windows[accountId] = List.of(windows);
  }

  @override
  Future<List<QuotaWindow>> windows(String accountId) async =>
      List.of(_windows[accountId] ?? const []);

  @override
  Future<List<QuotaWindow>> allWindows() async =>
      [for (final v in _windows.values) ...v];

  @override
  Future<void> appendSnapshot(String windowId, double value, {int? at}) async {
    final now = at ?? DateTime.now().millisecondsSinceEpoch;
    final list = _snapshots.putIfAbsent(windowId, () => []);
    if (list.isNotEmpty && now - list.last.at < 5 * 60 * 1000) return;
    list.add(SnapshotPoint(now, value));
  }

  @override
  Future<List<SnapshotPoint>> history(String windowId, {int days = 30}) async {
    final from = DateTime.now()
        .subtract(Duration(days: days))
        .millisecondsSinceEpoch;
    final list = (_snapshots[windowId] ?? const <SnapshotPoint>[])
        .where((p) => p.at >= from)
        .toList()
      ..sort((a, b) => a.at.compareTo(b.at));
    return list;
  }

  @override
  Future<int> pruneSnapshots({int days = 30}) async {
    final cutoff =
        DateTime.now().subtract(Duration(days: days)).millisecondsSinceEpoch;
    var removed = 0;
    for (final entry in _snapshots.entries) {
      final before = entry.value.length;
      entry.value.removeWhere((p) => p.at < cutoff);
      removed += before - entry.value.length;
    }
    return removed;
  }

  @override
  Future<void> saveCheckinRun(CheckinRun run) async => _runs[run.id] = run;

  @override
  Future<List<CheckinRun>> recentCheckins({int limit = 50}) async {
    final list = _runs.values.toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return list.take(limit).toList();
  }

  @override
  Future<CheckinRun?> lastCheckinToday(String accountId) async {
    final now = DateTime.now();
    final dayStart = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
    final list = _runs.values
        .where((r) => r.accountId == accountId && r.startedAt >= dayStart)
        .toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return list.isEmpty ? null : list.first;
  }

  @override
  Future<String?> setting(String key) async => _settings[key];

  @override
  Future<void> setSetting(String key, String value) async => _settings[key] = value;

  @override
  Future<Map<String, String>> allSettings() async => Map.of(_settings);
}