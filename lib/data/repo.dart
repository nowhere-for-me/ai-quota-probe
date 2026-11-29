import '../core/models.dart';

/// 一条历史快照。
class SnapshotPoint {
  const SnapshotPoint(this.at, this.value);
  final int at;
  final double value;
}

/// 数据访问接口。生产用 [Repository]（SQLite），测试用 `MemoryRepo`。
///
/// 抽出接口的原因：widget 测试跑在 FakeAsync 里，真实数据库 IO 会死锁；
/// 同时去掉 sqlite 依赖后，UI 测试可以在任何机器上跑。
abstract interface class Repo {
  Future<List<Account>> accounts({bool onlyEnabled = false});
  Future<Account?> account(String id);
  Future<void> saveAccount(Account a);
  Future<void> deleteAccount(String id);
  Future<bool> hasAccount({required String platform, required String label});

  Future<void> replaceWindows(String accountId, List<QuotaWindow> windows);
  Future<List<QuotaWindow>> windows(String accountId);
  Future<List<QuotaWindow>> allWindows();

  Future<void> appendSnapshot(String windowId, double value, {int? at});
  Future<List<SnapshotPoint>> history(String windowId, {int days = 30});
  Future<int> pruneSnapshots({int days = 30});

  Future<void> saveCheckinRun(CheckinRun run);
  Future<List<CheckinRun>> recentCheckins({int limit = 50});
  Future<CheckinRun?> lastCheckinToday(String accountId);

  Future<String?> setting(String key);
  Future<void> setSetting(String key, String value);
  Future<Map<String, String>> allSettings();
}