/// 积分/点数 → 人民币的估值表。
///
/// 为什么不是写死的常数：同一平台不同档位单价差 2~3 倍
/// （WorkBuddy 旗舰版 ¥0.014/积分，标准版 ¥0.0175，低频用户实测折合 ¥0.026），
/// 所以默认值只作为起点，用户可在设置里改。
library;

class CreditRate {
  const CreditRate({
    required this.platform,
    required this.cnyPerUnit,
    required this.source,
    required this.asOf,
  });

  final String platform;

  /// 1 积分 / 1 credit 折合多少人民币。
  final double cnyPerUnit;

  /// 这个数字从哪来，必须能追溯。
  final String source;

  /// 数据日期（年月）。
  final String asOf;
}

/// 默认估值表。全部标注来源与时间，界面上要原样展示。
const defaultRates = <String, CreditRate>{
  'workbuddy': CreditRate(
    platform: 'workbuddy',
    cnyPerUnit: 0.0156,
    source: '高级版 ¥140 / 9000 积分（官方价格页）',
    asOf: '2026-11',
  ),
  'trae': CreditRate(
    platform: 'trae',
    cnyPerUnit: 0.0223,
    source: 'Pro ¥89 / 4000 积分（社区实测账单）',
    asOf: '2026-11',
  ),
  'qoder': CreditRate(
    platform: 'qoder',
    cnyPerUnit: 0.02,
    source: '暂无官方单价，按同类编程工具均值估算',
    asOf: '2026-11',
  ),
};

/// 无平台专属单价时的兜底值。
const fallbackRate = CreditRate(
  platform: '*',
  cnyPerUnit: 0.02,
  source: '通用兜底：按同类工具均值',
  asOf: '2026-11',
);

/// 把积分数换算成人民币。
///
/// `rates` 是「设置里覆盖过的值」，优先于默认表。
double creditsToCny(
  double units, {
  required String platform,
  Map<String, double> rates = const {},
}) {
  final override = rates[platform];
  final rate = override ??
      defaultRates[platform]?.cnyPerUnit ??
      fallbackRate.cnyPerUnit;
  return units * rate;
}

/// 取某平台当前生效的单价与来源说明（供 UI 展示）。
({double rate, String source, bool overridden}) rateInfoFor(
  String platform, {
  Map<String, double> rates = const {},
}) {
  final override = rates[platform];
  if (override != null) {
    return (rate: override, source: '你手动设置的单价', overridden: true);
  }
  final d = defaultRates[platform];
  if (d != null) {
    return (rate: d.cnyPerUnit, source: '${d.source} · ${d.asOf}', overridden: false);
  }
  return (
    rate: fallbackRate.cnyPerUnit,
    source: '${fallbackRate.source} · ${fallbackRate.asOf}',
    overridden: false
  );
}