import 'package:ai_quota/core/usage_series.dart';
import 'package:ai_quota/data/repo.dart';
import 'package:flutter_test/flutter_test.dart';

SnapshotPoint point(DateTime at, double value) =>
    SnapshotPoint(at.millisecondsSinceEpoch, value);

void main() {
  test('自然日窗口跨月、含闰日；忽略窗口外和未来，截止时刻仍计入', () {
    final first = DateTime(2024, 2, 28);
    final now = DateTime(2024, 3, 1, 0, 0, 0, 1);
    final result = buildUsageDays([
      point(first.subtract(const Duration(milliseconds: 1)), 100),
      point(first, 75),
      point(now, 20),
      point(now.add(const Duration(milliseconds: 1)), 0),
    ], now: now.toUtc(), days: 3);

    expect(result.map((d) => d.date), [
      first,
      DateTime(2024, 2, 29),
      DateTime(2024, 3, 1),
    ]);
    expect(result.every((d) => !d.date.isUtc), isTrue);
    expect(result.map((d) => d.samples), [1, 0, 1]);
    expect(result.map((d) => d.closing), [75, null, 20]);
    expect(result.map((d) => d.estimatedUse), [null, null, null]);
  });

  test('乱序去重，保留最后有效值；只累加下降段，不抵扣回升', () {
    DateTime at(int hour) => DateTime(2026, 6, 10, hour);
    final history = List<SnapshotPoint>.unmodifiable([
      point(at(11), 88),
      point(at(8), 100),
      point(at(9), 1),
      point(at(10), 95),
      point(at(9), 80),
      point(at(9), double.nan),
      point(at(12), double.infinity),
      point(at(7), double.negativeInfinity),
    ]);
    final day = buildUsageDays(history, now: at(13), days: 1).single;
    expect(day.samples, 4);
    expect(day.closing, 88);
    expect(day.estimatedUse, 27); // 100 → 80 与 95 → 88。
  });

  test('午夜分界：隔夜下降不计，只有持平或回升时估算为零', () {
    final midnight = DateTime(2026, 11, 2);
    final now = DateTime(2026, 11, 2, 12);
    final result = buildUsageDays([
      point(DateTime(2026, 11, 1, 12), 95),
      point(midnight.subtract(const Duration(milliseconds: 1)), 90),
      point(midnight, 20),
      point(DateTime(2026, 11, 2, 1), 20),
      point(now, 25),
    ], now: now, days: 2);
    expect(result.map((d) => d.date), [DateTime(2026, 11, 1), midnight]);
    expect(result.map((d) => d.samples), [2, 3]);
    expect(result.map((d) => d.closing), [90, 25]);
    expect(result.map((d) => d.estimatedUse), [5, 0]);
  });

  test('空历史返回固定日期、无收盘或估算；零天返回空列表', () {
    final now = DateTime(2026, 1, 1);
    final days = buildUsageDays([], now: now, days: 2);
    expect(days.map((d) => d.date), [DateTime(2025, 12, 31), now]);
    expect(days.map((d) => d.samples), [0, 0]);
    expect(days.map((d) => d.closing), [null, null]);
    expect(days.map((d) => d.estimatedUse), [null, null]);
    expect(buildUsageDays([point(now, 3)], now: now, days: 0), isEmpty);
  });
}
