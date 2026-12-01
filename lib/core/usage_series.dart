import '../data/repo.dart';

/// 一个本地自然日内实际观测到的剩余额度及估算用量。
class UsageDay {
  const UsageDay({
    required this.date,
    required this.samples,
    required this.closing,
    required this.estimatedUse,
  });

  final DateTime date;
  final int samples;
  final double? closing;
  final double? estimatedUse;
}

/// 从早到晚列出含今天在内的 [days] 天；缺少观测的日子不补值。
List<UsageDay> buildUsageDays(
  List<SnapshotPoint> history, {
  required DateTime now,
  required int days,
}) {
  if (days <= 0) return [];
  final local = now.toLocal();
  // 按日历构造日期，不减 24 小时：夏令时切换日可能不是 24 小时。
  DateTime dateAt(int index) =>
      DateTime(local.year, local.month, local.day - days + 1 + index);
  final firstAt = dateAt(0).millisecondsSinceEpoch;
  final lastAt = now.millisecondsSinceEpoch;

  // 覆写同一时间戳，保留输入中最后一条有效记录，不改变原列表。
  final values = <int, double>{};
  for (final point in history) {
    if (point.at >= firstAt && point.at <= lastAt && point.value.isFinite) {
      values[point.at] = point.value;
    }
  }
  final times = values.keys.toList()..sort();
  var cursor = 0;
  return List.generate(days, (i) {
    final nextDay = dateAt(i + 1).millisecondsSinceEpoch;
    final start = cursor;
    double? closing;
    var use = 0.0;
    while (cursor < times.length && times[cursor] < nextDay) {
      final value = values[times[cursor++]]!;
      if (closing != null && closing > value) use += closing - value;
      closing = value;
    }
    final samples = cursor - start;
    return UsageDay(
      date: dateAt(i),
      samples: samples,
      closing: closing,
      estimatedUse: samples >= 2 && use.isFinite ? use : null,
    );
  });
}
