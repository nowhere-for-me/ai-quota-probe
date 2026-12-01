import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:ai_quota/core/models.dart';
import 'package:ai_quota/data/db.dart';
import 'package:ai_quota/data/repository.dart';

void main() {
  sqfliteFfiInit();
  late Repository repo;

  setUp(() async {
    final db = await openAppDb(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    repo = Repository(db);
  });

  Account sampleAccount(String id) => Account(
        id: id,
        platform: 'deepseek',
        label: '主号',
        authKind: AuthKind.apiKey,
        secretRef: 'secret_$id',
      );

  test('账号增删查', () async {
    await repo.saveAccount(sampleAccount('a1'));
    final list = await repo.accounts();
    expect(list.length, 1);
    expect(list.first.platform, 'deepseek');
    expect(await repo.hasAccount(platform: 'deepseek', label: '主号'), isTrue);

    await repo.saveAccount(sampleAccount('a1').copyWith(label: '改名'));
    expect((await repo.account('a1'))!.label, '改名');

    await repo.deleteAccount('a1');
    expect(await repo.accounts(), isEmpty);
  });

  test('窗口替换 + 比例计算 + 级联删除', () async {
    await repo.saveAccount(sampleAccount('a1'));
    await repo.replaceWindows('a1', [
      const QuotaWindow(
        id: 'w1',
        accountId: 'a1',
        metric: 'balance',
        kind: WindowKind.money,
        unit: 'CNY',
        window: 'balance',
        remaining: 12.5,
      ),
      const QuotaWindow(
        id: 'w2',
        accountId: 'a1',
        metric: 'weekly',
        kind: WindowKind.quota,
        unit: '次',
        window: 'weekly',
        limitValue: 100,
        remaining: 20,
      ),
    ]);
    final ws = await repo.windows('a1');
    expect(ws.length, 2);
    expect(ws.firstWhere((w) => w.id == 'w1').remainingRatio, isNull);
    expect(ws.firstWhere((w) => w.id == 'w2').remainingRatio, closeTo(0.2, 1e-9));

    // Status writes happen after each refresh, including failed refreshes.
    await repo.saveAccount(sampleAccount('a1').copyWith(status: 'ok'));
    await repo.saveAccount(sampleAccount('a1').copyWith(status: 'expired'));
    expect((await repo.windows('a1')).map((w) => w.id), containsAll(['w1', 'w2']));
    await repo.deleteAccount('a1');
    expect(await repo.allWindows(), isEmpty);
  });

  test('快照 5 分钟去重 + 历史查询 + 裁剪', () async {
    // 必须用「相对现在」的时间：history() 只返回最近 30 天。
    final t0 = DateTime.now()
        .subtract(const Duration(days: 2))
        .millisecondsSinceEpoch;
    await repo.appendSnapshot('w1', 10, at: t0);
    await repo.appendSnapshot('w1', 11, at: t0 + 60 * 1000); // 1 分钟后，丢弃
    await repo.appendSnapshot('w1', 12, at: t0 + 6 * 60 * 1000); // 6 分钟后，保留
    final h = await repo.history('w1');
    expect(h.length, 2);
    expect(h.first.value, 10);
    expect(h.last.value, 12);

    final pruned = await repo.pruneSnapshots(days: 1);
    expect(pruned, greaterThanOrEqualTo(2));
  });

  test('设置读写', () async {
    expect(await repo.setting('fx.usd'), isNull);
    await repo.setSetting('fx.usd', '7.2');
    expect(await repo.setting('fx.usd'), '7.2');
    await repo.setSetting('fx.usd', '7.3');
    expect((await repo.allSettings())['fx.usd'], '7.3');
  });

  test('签到记录：今日查询', () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await repo.saveCheckinRun(CheckinRun(
      id: 'r1',
      accountId: 'a1',
      startedAt: now,
      status: 'ok',
      gain: 100,
    ));
    final last = await repo.lastCheckinToday('a1');
    expect(last, isNotNull);
    expect(last!.gain, 100);
    expect(await repo.recentCheckins(), hasLength(1));
  });
}