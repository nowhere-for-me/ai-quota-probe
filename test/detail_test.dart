import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:ai_quota/data/db.dart';
import 'package:ai_quota/data/repository.dart';
import 'package:ai_quota/widgets/sparkline.dart';

void main() {
  group('normalizePoints', () {
    test('空列表', () => expect(normalizePoints(const []), isEmpty));

    test('单点居中', () => expect(normalizePoints(const [5]), const [0.5]));

    test('全相等时画中线，不假装有波动', () {
      expect(normalizePoints(const [3, 3, 3]), const [0.5, 0.5, 0.5]);
    });

    test('按最大最小归一', () {
      final r = normalizePoints(const [10, 20, 15]);
      expect(r[0], 0);
      expect(r[1], 1);
      expect(r[2], closeTo(0.5, 1e-9));
    });
  });

  test('历史快照按时间升序、可按窗口取', () async {
    sqfliteFfiInit();
    final db = await openAppDb(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    final repo = Repository(db);
    final now = DateTime.now();
    final t0 = now.subtract(const Duration(days: 2)).millisecondsSinceEpoch;

    await repo.appendSnapshot('w1', 5, at: t0);
    await repo.appendSnapshot('w1', 7, at: t0 + 10 * 60 * 1000);
    await repo.appendSnapshot('w1', 6, at: t0 + 20 * 60 * 1000);
    await repo.appendSnapshot('w2', 99, at: t0);

    final h = await repo.history('w1');
    expect(h.length, 3);
    expect(h.first.value, 5);
    expect(h.last.value, 6);
    expect((await repo.history('w2')).single.value, 99);

    // 超出保留期的数据不应返回
    await repo.appendSnapshot('w1', 1,
        at: now.subtract(const Duration(days: 60)).millisecondsSinceEpoch);
    expect((await repo.history('w1')).length, 3);
  });
}