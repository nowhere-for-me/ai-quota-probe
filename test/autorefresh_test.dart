import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/app.dart';
import 'package:ai_quota/core/models.dart';
import 'package:ai_quota/data/memory_repo.dart';
import 'package:ai_quota/data/secrets.dart';
import 'package:ai_quota/providers/quota_provider.dart';
import 'package:ai_quota/state/app_state.dart';

/// 记录调用次数，并返回固定余额。
class CountingProvider implements QuotaProvider {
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
    calls++;
    return [
      QuotaWindow(
        id: '${ctx.account.id}_balance',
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
  late CountingProvider provider;
  late AppState state;

  setUp(() async {
    repo = MemoryRepo();
    provider = CountingProvider();
    state = AppState(
      repo: repo,
      secrets: MemorySecretStore(),
      registry: ProviderRegistry([provider]),
    );
    await repo.saveAccount(const Account(
      id: 'a1',
      platform: 'deepseek',
      label: '主号',
      authKind: AuthKind.apiKey,
      secretRef: 'secret_a1',
    ));
    await state.completeOnboarding();
    await state.load();
  });

  test('有账号但没缓存时 needsRefresh 为 true', () {
    expect(state.windowsByAccount['a1'], isEmpty);
    expect(state.needsRefresh, isTrue);
  });

  test('刷新后记录时间戳；但下次打开仍会再刷（策略变更）', () async {
    await state.refreshAll();
    expect(provider.calls, 1);
    expect((await repo.setting('last_refresh_at')), isNotNull);
    expect(state.lastRefresh, isNotNull);
    // 用户选了「每次打开都刷新」，所以宁可多刷一次也不显示旧数
    expect(state.needsRefresh, isTrue);
  });

  testWidgets('冷启动自动拉一次，不用手动下拉', (tester) async {
    await tester.pumpWidget(AiQuotaApp(state: state));
    await tester.pumpAndSettle();

    expect(provider.calls, greaterThanOrEqualTo(1), reason: '打开就应自动刷新');
    expect(find.text('¥1.72'), findsWidgets);
  });
}