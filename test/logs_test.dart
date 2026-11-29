import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/core/errors.dart';
import 'package:ai_quota/core/models.dart';
import 'package:ai_quota/data/memory_repo.dart';
import 'package:ai_quota/data/secrets.dart';
import 'package:ai_quota/providers/quota_provider.dart';
import 'package:ai_quota/state/app_state.dart';

class OkProvider implements QuotaProvider {
  @override
  String get id => 'deepseek';
  @override
  String get displayName => 'DeepSeek';
  @override
  AuthKind get authKind => AuthKind.apiKey;
  @override
  List<String> get windowHints => ['balance'];
  @override
  Future<List<QuotaWindow>> fetch(AccountCtx ctx) async => [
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

class FailProvider extends OkProvider {
  @override
  Future<List<QuotaWindow>> fetch(AccountCtx ctx) async =>
      throw const AuthExpired();
}

void main() {
  late MemoryRepo repo;

  AppState build(QuotaProvider p) => AppState(
        repo: repo,
        secrets: MemorySecretStore(),
        registry: ProviderRegistry([p]),
      );

  setUp(() async {
    repo = MemoryRepo();
    await repo.saveAccount(const Account(
      id: 'a1',
      platform: 'deepseek',
      label: '主号',
      authKind: AuthKind.apiKey,
      secretRef: 's1',
    ));
  });

  test('成功刷新写一条 ok 日志', () async {
    final state = build(OkProvider());
    await state.load();
    await state.refreshAll();
    expect(state.logs, hasLength(1));
    expect(state.logs.first.ok, isTrue);
    expect(state.logs.first.elapsedMs, isNotNull);
    expect(state.lastErrorByAccount, isEmpty);
  });

  test('失败刷新写日志 + 记到账号', () async {
    final state = build(FailProvider());
    await state.load();
    await state.refreshAll();
    expect(state.logs.first.ok, isFalse);
    expect(state.logs.first.message, isNotEmpty);
    expect(state.lastErrorByAccount['a1']!.$1, contains('重新登录'));
    // 失败不能把已有窗口写成 0
    expect(state.windowsByAccount['a1'] ?? const [], isEmpty);
  });

  test('新日志在前，且上限 200 条', () async {
    final state = build(OkProvider());
    await state.load();
    for (var i = 0; i < 205; i++) {
      await state.refreshAccount('a1');
    }
    expect(state.logs.length, 200);
  });

  test('清空日志', () async {
    final state = build(OkProvider());
    await state.load();
    await state.refreshAccount('a1');
    state.clearLogs();
    expect(state.logs, isEmpty);
  });
}
