import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:ai_quota/app.dart';
import 'package:ai_quota/core/models.dart';
import 'package:ai_quota/data/db.dart';
import 'package:ai_quota/data/repository.dart';
import 'package:ai_quota/data/secrets.dart';
import 'package:ai_quota/providers/quota_provider.dart';
import 'package:ai_quota/state/app_state.dart';

void main() {
  sqfliteFfiInit();
  late AppState state;

  setUp(() async {
    final db = await openAppDb(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    state = AppState(
      repo: Repository(db),
      secrets: MemorySecretStore(),
      registry: ProviderRegistry(),
    );
    // 这些测试针对主界面，跳过引导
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
    expect(find.text('还没有可签到的平台'), findsOneWidget);

    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle();
    expect(find.text('汇率'), findsOneWidget);
  });

  testWidgets('有数据时显示合计余额与低额度计数', (tester) async {
    await seed();
    await tester.pumpWidget(AiQuotaApp(state: state));
    await tester.pumpAndSettle();

    expect(find.text('¥110.00'), findsOneWidget); // 合计
    expect(find.text('1 个账号'), findsOneWidget);
    expect(find.text('1 个低额度'), findsOneWidget); // 10/100 = 10%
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