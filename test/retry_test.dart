import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/core/errors.dart';
import 'package:ai_quota/core/models.dart';
import 'package:ai_quota/data/memory_repo.dart';
import 'package:ai_quota/data/secrets.dart';
import 'package:ai_quota/providers/quota_provider.dart';
import 'package:ai_quota/state/app_state.dart';

class ScriptedProvider implements QuotaProvider {
  ScriptedProvider(this.script);
  /// 依次抛出的错误；null 表示这次成功。
  final List<ProviderError?> script;
  int calls = 0;

  @override
  String get id => 'deepseek';
  @override
  String get displayName => 'DeepSeek';
  @override
  AuthKind get authKind => AuthKind.apiKey;
  @override
  List<String> get windowHints => ['balance'];

  @override
  Future<List<QuotaWindow>> fetch(AccountCtx ctx) async {
    final i = calls;
    calls++;
    final e = i < script.length ? script[i] : null;
    if (e != null) throw e;
    return [
      QuotaWindow(
        id: '${ctx.account.id}_b',
        accountId: ctx.account.id,
        metric: 'balance',
        kind: WindowKind.money,
        unit: 'CNY',
        window: 'balance',
        remaining: 1.72,
      ),
    ];
  }
}

void main() {
  late MemoryRepo repo;

  Future<AppState> stateWith(QuotaProvider p) async {
    repo = MemoryRepo();
    await repo.saveAccount(const Account(
      id: 'a1',
      platform: 'deepseek',
      label: '主号',
      authKind: AuthKind.apiKey,
      secretRef: 's1',
    ));
    final s = AppState(
      repo: repo,
      secrets: MemorySecretStore(),
      registry: ProviderRegistry([p]),
    );
    await s.load();
    return s;
  }

  test('网络失败重试后成功', () async {
    final p = ScriptedProvider(
        [const NetworkError(), const NetworkError(), null]);
    final s = await stateWith(p);
    await s.refreshAccount('a1');
    expect(p.calls, 3);
    expect(s.windowsByAccount['a1'], isNotEmpty);
    expect(s.lastErrorByAccount, isEmpty);
  });

  test('重试耗尽后保留失败状态', () async {
    final p = ScriptedProvider(
        [const NetworkError(), const NetworkError(), const NetworkError()]);
    final s = await stateWith(p);
    await s.refreshAccount('a1');
    expect(p.calls, 3);
    expect(s.lastErrorByAccount['a1'], isNotNull);
    expect(s.lastErrorByAccount['a1']!.$1, contains('网络'));
  });

  test('鉴权失败不重试（避免更快被风控）', () async {
    final p = ScriptedProvider([const AuthExpired()]);
    final s = await stateWith(p);
    await s.refreshAccount('a1');
    expect(p.calls, 1);
    expect(s.lastErrorByAccount['a1']!.$1, contains('重新登录'));
  });

  test('解析失败不重试', () async {
    final p = ScriptedProvider([const ParseFailed()]);
    final s = await stateWith(p);
    await s.refreshAccount('a1');
    expect(p.calls, 1);
  });

  test('全部失败保留金额与原成功时间；恢复时清除红色错误', () async {
    final p = ScriptedProvider([null, const AuthExpired(), null]);
    final s = await stateWith(p);
    await s.refreshAll();
    final at = s.lastRefreshAt;
    await s.refreshAll();
    expect(s.lastRefreshAt, at);
    expect(s.balanceCny, 1.72);
    expect(s.lastErrorByAccount, contains('a1'));
    await s.refreshAccount('a1');
    expect(s.lastError, isNull);
    expect(s.lastErrorByAccount, isEmpty);
  });

  test('同时下拉与刷新详情只发一次请求', () async {
    final provider = ScriptedProvider([null]);
    final s = await stateWith(provider);
    await Future.wait([s.refreshAll(), s.refreshAll(), s.refreshAccount('a1')]);
    expect(provider.calls, 1);
    expect(s.loading, isFalse);
  });

  test('删除正在刷新的账户不会被迟到响应恢复', () async {
    final s = await stateWith(ScriptedProvider([null]));
    await Future.wait([s.refreshAccount('a1'), s.removeAccount('a1')]);
    expect(await repo.accounts(), isEmpty);
    expect(s.windowsByAccount, isEmpty);
    expect(s.lastErrorByAccount, isEmpty);
  });

  test('打开即刷新：刚刷过也要再刷', () async {
    final p = ScriptedProvider([null, null]);
    final s = await stateWith(p);
    await s.refreshAll();
    expect(s.needsRefresh, isTrue, reason: '用户选了每次打开都刷新');
    await s.refreshAll();
    expect(p.calls, 2);
  });
}
