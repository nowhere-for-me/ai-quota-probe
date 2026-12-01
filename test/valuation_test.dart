import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/core/models.dart';
import 'package:ai_quota/core/valuation.dart';
import 'package:ai_quota/data/memory_repo.dart';
import 'package:ai_quota/data/secrets.dart';
import 'package:ai_quota/providers/quota_provider.dart';
import 'package:ai_quota/state/app_state.dart';

void main() {
  group('单价换算', () {
    test('有专属单价时用它', () {
      expect(creditsToCny(1000, platform: 'workbuddy'), closeTo(15.6, 1e-9));
      expect(creditsToCny(4000, platform: 'trae'), closeTo(89.2, 1e-9));
    });

    test('未知平台走兜底', () {
      expect(creditsToCny(1000, platform: 'unknown'), closeTo(20, 1e-9));
    });

    test('用户覆盖优先于默认表', () {
      expect(
        creditsToCny(1000, platform: 'workbuddy', rates: {'workbuddy': 0.03}),
        closeTo(30, 1e-9),
      );
    });

    test('来源信息能区分「默认」与「你改的」', () {
      final d = rateInfoFor('trae');
      expect(d.overridden, isFalse);
      expect(d.source, contains('4000 积分'));
      final o = rateInfoFor('trae', rates: {'trae': 0.5});
      expect(o.overridden, isTrue);
      expect(o.rate, 0.5);
    });
  });

  group('接入合计', () {
    late AppState state;

    setUp(() async {
      final repo = MemoryRepo();
      await repo.saveAccount(const Account(
        id: 'w1',
        platform: 'workbuddy',
        label: 'WB',
        authKind: AuthKind.apiKey,
        secretRef: 's1',
      ));
      await repo.saveAccount(const Account(
        id: 'd1',
        platform: 'deepseek',
        label: 'DS',
        authKind: AuthKind.apiKey,
        secretRef: 's2',
      ));
      // 1000 积分 ≈ ¥15.6
      await repo.replaceWindows('w1', [
        const QuotaWindow(
          id: 'w1_c',
          accountId: 'w1',
          metric: 'credits',
          kind: WindowKind.credits,
          unit: '积分',
          window: 'balance',
          remaining: 1000,
        ),
      ]);
      // ¥50 真实余额
      await repo.replaceWindows('d1', [
        const QuotaWindow(
          id: 'd1_b',
          accountId: 'd1',
          metric: 'balance',
          kind: WindowKind.money,
          unit: 'CNY',
          window: 'balance',
          remaining: 50,
        ),
      ]);
      state = AppState(
        repo: repo,
        secrets: MemorySecretStore(),
        registry: ProviderRegistry(),
      );
      await state.load();
    });

    test('余额与估算分开算，合计相加', () {
      expect(state.balanceCny, closeTo(50, 1e-9));
      expect(state.estimatedCny, closeTo(15.6, 1e-9));
      expect(state.totalCny, closeTo(65.6, 1e-9));
    });

    test('汇总不重复加入 Kimi 余额明细，也不把未知币种当人民币', () {
      final balance = state.windowsByAccount['d1']!.first;
      state.windowsByAccount = {...state.windowsByAccount, 'd1': [balance,
        const QuotaWindow(id: 'detail', accountId: 'd1', metric: 'balance_split', kind: WindowKind.money, unit: 'CNY', window: 'balance', remaining: 50),
        const QuotaWindow(id: 'foreign', accountId: 'd1', metric: 'balance', kind: WindowKind.money, unit: 'EUR', window: 'balance', remaining: 10),
      ]};
      expect(state.balanceCny, 50);
    });

    test('改单价后估算跟着变，余额不变', () async {
      await state.setCreditRate('workbuddy', 0.03);
      expect(state.estimatedCny, closeTo(30, 1e-9));
      expect(state.balanceCny, closeTo(50, 1e-9));
      expect(state.totalCny, closeTo(80, 1e-9));
    });

    test('单价持久化，重启仍生效', () async {
      await state.setCreditRate('trae', 0.5);
      await state.load();
      expect(state.creditRates['trae'], 0.5);
    });

    test('清除自定义单价回到默认', () async {
      await state.setCreditRate('workbuddy', 0.09);
      await state.setCreditRate('workbuddy', null);
      expect(state.estimatedCny, closeTo(15.6, 1e-9));
      expect(state.creditRates.containsKey('workbuddy'), isFalse);
    });

    test('签到收益折算', () {
      expect(state.gainToCny('trae', 150), closeTo(3.345, 1e-9));
      expect(state.gainToCny('trae', null), 0);
    });
  });
}
