import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../backup/backup_store.dart';
import '../core/credential_endpoint.dart';
import '../core/errors.dart';
import '../core/valuation.dart';
import '../core/models.dart';
import '../data/repo.dart';
import '../data/secrets.dart';
import '../checkin/models.dart';
import '../checkin/platforms.dart';
import '../checkin/web_session.dart';
import '../data/lock.dart';
import '../providers/quota_provider.dart';

/// 一条刷新日志。
class RefreshLog {
  const RefreshLog({
    required this.at,
    required this.accountId,
    required this.platform,
    required this.label,
    required this.ok,
    this.message,
    this.elapsedMs,
  });

  final DateTime at;
  final String accountId;
  final String platform;
  final String label;
  final bool ok;
  final String? message;
  final int? elapsedMs;
}

/// 应用级状态：账号、窗口、刷新。
class AppState extends ChangeNotifier {
  AppState({
    required this.repo,
    required this.secrets,
    required this.registry,
    CheckinPlatforms? checkins,
    Dio? dio,
    double usdRate = 7.2,
  })  : checkins = checkins ?? CheckinPlatforms(),
        _dio = dio ?? Dio(),
        _usdRate = usdRate;

  final Repo repo;
  final SecretStore secrets;
  final ProviderRegistry registry;

  /// 签到平台（与额度 provider 分开）。
  final CheckinPlatforms checkins;

  /// 最近一次签到结果，按账号。
  final Map<String, CheckinResult> checkinResults = {};
  bool checkinRunning = false;
  final Dio _dio;

  /// 备份服务（导出/导入都走它）。
  late final BackupStore backupStore =
      BackupStore(repo: repo, secrets: secrets);

  double _usdRate;
  double get usdRate => _usdRate;
  set usdRate(double v) {
    _usdRate = v;
    notifyListeners();
  }

  /// 是否设过密码（保护 API 管理页）。
  bool hasPasscode = false;

  /// 设置/校验密码。
  Future<void> setPasscode(String passcode) async {
    final salt = _hasher.newSalt();
    await repo.setSetting('lock.salt', salt);
    await repo.setSetting('lock.hash', _hasher.hash(passcode, salt));
    hasPasscode = true;
    notifyListeners();
  }

  Future<bool> verifyPasscode(String passcode) async {
    final salt = await repo.setting('lock.salt');
    final hash = await repo.setting('lock.hash');
    if (salt == null || hash == null) return false;
    return _hasher.verify(passcode, salt, hash);
  }

  Future<void> clearPasscode() async {
    await repo.setSetting('lock.salt', '');
    await repo.setSetting('lock.hash', '');
    hasPasscode = false;
    notifyListeners();
  }

  final _hasher = PasscodeHasher();

  /// 用户覆盖过的积分单价（平台 → 元/积分），来自设置。
  Map<String, double> creditRates = {};

  Future<void> setCreditRate(String platform, double? cnyPerUnit) async {
    if (cnyPerUnit == null) {
      creditRates = {...creditRates}..remove(platform);
      await repo.setSetting('rate.$platform', '');
    } else {
      creditRates = {...creditRates, platform: cnyPerUnit};
      await repo.setSetting('rate.$platform', '$cnyPerUnit');
    }
    notifyListeners();
  }

  Future<void> _loadRates() async {
    final all = await repo.allSettings();
    final map = <String, double>{};
    for (final e in all.entries) {
      if (!e.key.startsWith('rate.')) continue;
      final v = double.tryParse(e.value);
      if (v != null && v > 0) map[e.key.substring(5)] = v;
    }
    creditRates = map;
  }

  List<Account> accounts = const [];
  Map<String, List<QuotaWindow>> windowsByAccount = const {};
  bool onboarded = false;

  /// 上次成功刷新的时间戳（持久化，重启后仍有效）。
  int? lastRefreshAt;
  bool loading = false;
  DateTime? lastRefresh;
  String? lastError;

  /// 最近的刷新日志，新的在前。仅存内存，最多 200 条。
  final List<RefreshLog> logs = [];
  static const _maxLogs = 200;

  /// 每个账号最后一次失败的原因与时间。
  final Map<String, (String, DateTime)> lastErrorByAccount = {};

  // ---------- 读取 ----------

  Future<void> load() async {
    accounts = await repo.accounts();
    final map = <String, List<QuotaWindow>>{};
    for (final a in accounts) {
      map[a.id] = await repo.windows(a.id);
    }
    windowsByAccount = map;
    onboarded = (await repo.setting('onboarded')) == '1';
    await _loadRates();
    hasPasscode = (await repo.setting('lock.hash') ?? '').isNotEmpty;
    lastRefreshAt = int.tryParse(await repo.setting('last_refresh_at') ?? '');
    notifyListeners();
  }

  // ---------- 写入 ----------

  Future<String> addAccount({
    required String platform,
    required String label,
    required String secret,
    String? baseUrl,
    double? quotaPerUnit,
  }) async {
    final provider = registry.byId(platform);
    final checkin = checkins.byId(platform);
    if (provider == null && checkin == null) {
      throw StateError('未注册的平台：$platform');
    }
    if (checkin != null && !webCheckinConfigs.containsKey(platform)) {
      final bad = checkin.validateSecret(secret);
      if (bad != null) throw FormatException(bad);
    }
    if (provider?.authKind == AuthKind.relay) {
      final b = baseUrl?.trim() ?? '';
      if (b.isEmpty) throw const FormatException('中转站需要填 base URL');
      if (credentialEndpoint(b) == null) {
        throw const FormatException('请填 HTTPS 站点地址，不含用户名、密码、查询参数或片段');
      }
    }
    final id = '${platform}_${DateTime.now().millisecondsSinceEpoch}';
    final ref = 'secret_$id';
    await secrets.write(ref, secret);
    await repo.saveAccount(Account(
      id: id,
      platform: platform,
      label: label,
      authKind: provider?.authKind ?? AuthKind.apiKey,
      secretRef: ref,
      baseUrl: baseUrl?.trim().replaceAll(RegExp(r'/+$'), ''),
      quotaPerUnit: quotaPerUnit,
    ));
    await load();
    await refreshAccount(id);
    return id;
  }

  final _removing = <String>{};
  final _refreshing = <String, Future<void>>{};
  Future<void>? _batch;

  Future<void> removeAccount(String id) async {
    if (!_removing.add(id)) return;
    try {
      // Let an in-flight write finish first: a late response must not recreate
      // an account after its secret and snapshots have been removed.
      await _refreshing[id];
      final acc = _find(id);
      await repo.deleteAccount(id);
      if (acc != null) await secrets.delete(acc.secretRef);
      _clearRefreshError(id);
      checkinResults.remove(id);
      await load();
    } finally {
      _removing.remove(id);
    }
  }

  void _clearRefreshError(String id) {
    lastErrorByAccount.remove(id);
    lastError = lastErrorByAccount.values.isEmpty
        ? null
        : lastErrorByAccount.values.reduce((a, b) => a.$2.isAfter(b.$2) ? a : b).$1;
  }

  // ---------- 刷新 ----------

  Future<void> completeOnboarding() async {
    await repo.setSetting('onboarded', '1');
    onboarded = true;
    notifyListeners();
  }

  /// 打开 App 就刷新：只要有账号，一律拉最新。
  ///
  /// 早先这里有「5 分钟内不重复刷新」的节流，但用户明确要求每次打开都刷；
  /// 节流带来的「显示旧数却不说」比省流量更糟。
  bool get needsRefresh => accounts.isNotEmpty;

  Future<void> refreshAll() => _batch ??= _runBatch().whenComplete(() {
    _batch = null;
  });

  Future<void> _runBatch() async {
    loading = true;
    notifyListeners();
    try {
      for (final a in List<Account>.from(accounts)) {
        if (a.enabled) await refreshAccount(a.id, notify: false);
      }
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// 同一账号的手动刷新与冷启动刷新共享请求。失败不覆盖旧窗口。
  Future<void> refreshAccount(String id, {bool notify = true}) async {
    if (_removing.contains(id)) return;
    await (_refreshing[id] ??= _refreshOne(id).whenComplete(() {
      _refreshing.remove(id);
    }));
    if (notify) notifyListeners();
  }

  Future<void> _refreshOne(String id) async {
    final acc = _find(id);
    if (acc == null) return;
    final provider = registry.byId(acc.platform);
    if (provider == null) return;

    final sw = Stopwatch()..start();
    try {
      final secret = await secrets.read(acc.secretRef);
      final ctx = AccountCtx(account: acc, dio: _dio, secret: secret);
      final ws = await _fetchWithRetry(provider, ctx, acc);
      if (_removing.contains(id)) return;
      await repo.replaceWindows(acc.id, ws);
      for (final w in ws) {
        if (w.remaining != null) {
          await repo.appendSnapshot(w.id, w.remaining!);
        }
      }
      final now = DateTime.now();
      final at = now.millisecondsSinceEpoch;
      await repo.saveAccount(acc.copyWith(status: 'ok', lastOkAt: at));
      await repo.setSetting('last_refresh_at', '$at');
      lastRefresh = now;
      lastRefreshAt = at;
      windowsByAccount = {...windowsByAccount, acc.id: ws};
      _clearRefreshError(id);
      _log(acc, ok: true, elapsedMs: sw.elapsedMilliseconds);
    } on ProviderError catch (e) {
      sw.stop();
      lastError = e.userHint;
      lastErrorByAccount[acc.id] = (e.userHint, DateTime.now());
      _log(acc,
          ok: false,
          message: '${e.userHint} · ${_clip(e.message)}',
          elapsedMs: sw.elapsedMilliseconds);
      // 只改状态，不动已有窗口 —— 这是「失败不写 0」的落点。
      await repo.saveAccount(acc.copyWith(status: _statusFor(e)));
    } on Object {
      sw.stop();
      const msg = '刷新失败，请稍后重试；已有数据已保留';
      await repo.saveAccount(acc.copyWith(status: 'unknown'));
      lastError = msg;
      lastErrorByAccount[acc.id] = (msg, DateTime.now());
      _log(acc, ok: false, message: msg, elapsedMs: sw.elapsedMilliseconds);
    }

    accounts = await repo.accounts();
  }

  /// 取某账号的凭据掩码（不解密展示明文）。
  Future<String> maskedSecret(String accountId) async {
    final acc = _find(accountId);
    if (acc == null) return '';
    final v = await secrets.read(acc.secretRef);
    if (v == null || v.isEmpty) return '（空）';
    return maskSecret(v);
  }

  Account? _find(String id) {
    for (final a in accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  /// 可签到的账号。
  List<Account> get checkinAccounts => accounts
      .where((a) => checkins.byId(a.platform) != null)
      .toList();

  /// 记录一次外部执行的签到结果（网页会话模式用）。
  Future<void> recordCheckinResult(String accountId, CheckinResult r) async {
    checkinResults[accountId] = r;
    await repo.saveCheckinRun(CheckinRun(
      id: '${accountId}_${DateTime.now().millisecondsSinceEpoch}',
      accountId: accountId,
      startedAt: DateTime.now().millisecondsSinceEpoch,
      status: r.status.name,
      gain: r.gain,
      message: r.message,
    ));
    notifyListeners();
  }

  Future<CheckinResult?> runCheckin(String accountId) async {
    final acc = _find(accountId);
    if (acc == null) return null;
    final platform = checkins.byId(acc.platform);
    if (platform == null) return null;
    final secret = await secrets.read(acc.secretRef) ?? '';
    CheckinResult result;
    try {
      result = await platform.run(_dio, acc, secret);
    } on Object catch (e) {
      result = CheckinResult(CheckinStatus.failed, message: '$e');
    }
    checkinResults[acc.id] = result;
    await repo.saveCheckinRun(CheckinRun(
      id: '${acc.id}_${DateTime.now().millisecondsSinceEpoch}',
      accountId: acc.id,
      startedAt: DateTime.now().millisecondsSinceEpoch,
      status: result.status.name,
      gain: result.gain,
      message: result.message,
    ));
    notifyListeners();
    return result;
  }

  /// 全部签到：严格串行，一个平台一个平台来。
  Future<void> runAllCheckins() async {
    if (checkinRunning) return;
    checkinRunning = true;
    notifyListeners();
    try {
      for (final a in checkinAccounts) {
        await runCheckin(a.id);
      }
    } finally {
      checkinRunning = false;
      notifyListeners();
    }
  }

  static String _clip(String s) =>
      s.length > 220 ? '${s.substring(0, 220)}…' : s;

  void _log(
    Account a, {
    required bool ok,
    String? message,
    int? elapsedMs,
  }) {
    logs.insert(
      0,
      RefreshLog(
        at: DateTime.now(),
        accountId: a.id,
        platform: a.platform,
        label: a.label,
        ok: ok,
        message: message,
        elapsedMs: elapsedMs,
      ),
    );
    if (logs.length > _maxLogs) logs.removeRange(_maxLogs, logs.length);
  }

  void clearLogs() {
    logs.clear();
    notifyListeners();
  }

  /// 网络抖动重试两次（300ms / 900ms）；鉴权、拦截、解析失败不重试——
  /// 那三种重试只会更快被风控。
  Future<List<QuotaWindow>> _fetchWithRetry(
    QuotaProvider provider,
    AccountCtx ctx,
    Account acc, {
    int attempts = 3,
  }) async {
    ProviderError lastError = const NetworkError();
    for (var i = 0; i < attempts; i++) {
      try {
        return await provider.fetch(ctx);
      } on ProviderError catch (e) {
        lastError = e;
        final retriable = e is NetworkError && e.retryable;
        if (!retriable || i == attempts - 1) rethrow;
        _log(acc,
            ok: false,
            message: '${e.userHint}（第 ${i + 1} 次，准备重试）');
        await Future<void>.delayed(Duration(milliseconds: i == 0 ? 300 : 900));
      }
    }
    throw lastError;
  }

  static String _statusFor(ProviderError e) => switch (e) {
        AuthExpired() => 'expired',
        Blocked() => 'blocked',
        RateLimited() => 'limited',
        _ => 'unknown',
      };

  // ---------- 汇总 ----------

  Iterable<QuotaWindow> get allWindows =>
      windowsByAccount.values.expand((e) => e);

  /// 余额折成人民币。未配置汇率的币种单独算不了，这里只处理 CNY/USD。
  double get moneyCny => allWindows
      .where((w) => w.kind == WindowKind.money && w.metric != 'balance_split' &&
          w.remaining != null && (w.unit == 'CNY' || w.unit == 'USD'))
      .fold<double>(0, (sum, w) {
    final v = w.remaining!;
    return sum + (w.unit == 'USD' ? v * _usdRate : v);
  });

  /// 积分类窗口（需要折算成钱才能进合计）。
  List<QuotaWindow> get creditWindows =>
      allWindows.where((w) => w.kind == WindowKind.credits).toList();

  /// 某个积分窗口折算成人民币。
  double estimateFor(QuotaWindow w) {
    final v = w.remaining;
    if (v == null) return 0;
    return creditsToCny(v, platform: _platformOf(w.accountId), rates: creditRates);
  }

  String _platformOf(String accountId) {
    for (final a in accounts) {
      if (a.id == accountId) return a.platform;
    }
    return '*';
  }

  /// 纯余额（钱），不含估算。
  double get balanceCny => moneyCny;

  /// 积分折算出来的估值（≈）。
  double get estimatedCny =>
      creditWindows.fold<double>(0, (sum, w) => sum + estimateFor(w));

  /// 合计 = 余额 + 估算。UI 上必须把两者分开标注。
  double get totalCny => balanceCny + estimatedCny;

  /// 把签到获得的积分换算成钱（用于在签到结果旁标注）。
  double gainToCny(String platform, double? gain) =>
      gain == null ? 0 : creditsToCny(gain, platform: platform, rates: creditRates);


}