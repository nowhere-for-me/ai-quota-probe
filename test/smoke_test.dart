import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/app.dart';
import 'package:ai_quota/core/models.dart';
import 'package:ai_quota/data/memory_repo.dart';
import 'package:ai_quota/data/secrets.dart';
import 'package:ai_quota/providers/quota_provider.dart';
import 'package:ai_quota/state/app_state.dart';

void main() {
  late AppState state;

  setUp(() async {
    state = AppState(
      repo: MemoryRepo(),
      secrets: MemorySecretStore(),
      registry: ProviderRegistry(),
    );
    await state.completeOnboarding();
  });

  Future<void> seed() async {
    await state.repo.saveAccount(const Account(
      id: 'a1',
      platform: 'deepseek',
      label: '主号',
      authKind: AuthKind.apiKey,
      secretRef: 'secret_a1',
      status: 'ok',
    ));
    await state.repo.replaceWindows('a1', [
      const QuotaWindow(
        id: 'a1_balance',
        accountId: 'a1',
        metric: 'balance',
        kind: WindowKind.money,
        unit: 'CNY',
        window: 'balance',
        limitValue: 200,
        used: 90,
        remaining: 110,
      ),
      const QuotaWindow(
        id: 'a1_weekly',
        accountId: 'a1',
        metric: 'weekly',
        kind: WindowKind.quota,
        unit: '次',
        window: 'weekly',
        limitValue: 100,
        used: 90,
        remaining: 10,
      ),
    ]);
    await state.load();
  }

  testWidgets('空状态：三个页签都在', (tester) async {
    await tester.pumpWidget(AiQuotaApp(state: state));
    await tester.pumpAndSettle();

    expect(find.text('总览'), findsWidgets);
    expect(find.text('还没有添加平台'), findsOneWidget);

    await tester.tap(find.text('签到').last);
    await tester.pumpAndSettle();
    expect(find.text('还没有可签到的账号'), findsOneWidget);

    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle();
    expect(find.text('汇率'), findsOneWidget);
  });

  testWidgets('缓存余额与最后成功更新时间一起显示', (tester) async {
    await state.repo.setSetting('last_refresh_at', '${DateTime.now().millisecondsSinceEpoch}');
    await seed();
    await tester.pumpWidget(AiQuotaApp(state: state));
    await tester.pumpAndSettle();

    expect(find.text('¥110.00'), findsWidgets); // 合计 + 卡片金额
    expect(find.text('1 个账号'), findsOneWidget);
    expect(find.textContaining('更新于'), findsOneWidget); // 刷新时间要标出来
    expect(find.textContaining('主号'), findsOneWidget);
    // 有上限的窗口才出现进度条
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });

  test('汇总计算：美元按汇率折算', () async {
    await seed();
    await state.repo.replaceWindows('a1', [
      const QuotaWindow(
        id: 'usd1',
        accountId: 'a1',
        metric: 'credits',
        kind: WindowKind.money,
        unit: 'USD',
        window: 'balance',
        remaining: 10,
      ),
    ]);
    await state.load();
    state.usdRate = 7.0;
    expect(state.moneyCny, closeTo(70, 1e-9));
  });
}