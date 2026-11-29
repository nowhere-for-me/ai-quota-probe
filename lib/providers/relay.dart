import '../core/errors.dart';
import '../core/models.dart';
import 'http.dart';
import 'quota_provider.dart';

/// 通用中转站。
///
/// 只读余额，**不做转发**——它不是网关，只是一个数据源。
/// 依次尝试三种站点风格：
///   1. new-api / one-api：GET {base}/api/user/self → data.quota ÷ QuotaPerUnit
///   2. OpenAI 兼容：GET {base}/v1/dashboard/billing/subscription + /usage
///   3. OpenRouter 风格：GET {base}/v1/credits
class RelayProvider implements QuotaProvider {
  @override
  String get id => 'relay';
  @override
  String get displayName => '自定义中转站';
  @override
  AuthKind get authKind => AuthKind.relay;
  @override
  List<String> get windowHints => ['balance'];

  /// new-api 默认 500000 quota = $1。
  static const defaultQuotaPerUnit = 500000.0;

  @override
  Future<List<QuotaWindow>> fetch(AccountCtx ctx) async {
    final base = ctx.account.baseUrl;
    if (base == null || base.trim().isEmpty) {
      throw const ParseFailed('中转站缺少 baseUrl');
    }
    final root = base.trim().replaceAll(RegExp(r'/+$'), '');
    final headers = {'Authorization': 'Bearer ${ctx.secret}'};
    final unit = ctx.account.quotaPerUnit ?? defaultQuotaPerUnit;

    ProviderError firstError = const ParseFailed('三种余额接口都没匹配上');

    // 1. new-api / one-api
    try {
      final json = await getJson(ctx.dio, '$root/api/user/self', headers: headers);
      return parseNewApi(json, ctx.account.id, quotaPerUnit: unit);
    } on ProviderError catch (e) {
      firstError = e;
    }

    // 2. OpenAI 兼容账单
    try {
      final sub = await getJson(
        ctx.dio,
        '$root/v1/dashboard/billing/subscription',
        headers: headers,
      );
      final usage = await getJson(
        ctx.dio,
        '$root/v1/dashboard/billing/usage',
        headers: headers,
      );
      return parseOpenAiBilling(sub, usage, ctx.account.id);
    } on ProviderError {
      // 继续试下一种
    }

    // 3. OpenRouter 风格
    try {
      final json = await getJson(ctx.dio, '$root/v1/credits', headers: headers);
      return parseCredits(json, ctx.account.id);
    } on ProviderError {
      throw firstError;
    }
  }

  static List<QuotaWindow> parseNewApi(
    Map<String, dynamic> json,
    String accountId, {
    double quotaPerUnit = defaultQuotaPerUnit,
  }) {
    final data = json['data'];
    if (data is! Map) throw const ParseFailed('data 缺失');
    final quota = parseNumber(data['quota']);
    if (quota == null) throw const ParseFailed('quota 缺失');
    final usd = quotaPerUnit > 0 ? quota / quotaPerUnit : quota;
    final used = parseNumber(data['used_quota']);
    return [
      QuotaWindow(
        id: '${accountId}_balance',
        accountId: accountId,
        metric: 'balance',
        kind: WindowKind.money,
        unit: 'USD',
        window: 'balance',
        remaining: usd,
        used: used == null ? null : (quotaPerUnit > 0 ? used / quotaPerUnit : used),
        source: QuotaSource.relay,
        status: WindowStatus.ok,
      ),
    ];
  }

  static List<QuotaWindow> parseOpenAiBilling(
    Map<String, dynamic> sub,
    Map<String, dynamic> usage,
    String accountId,
  ) {
    final hardLimit = parseNumber(sub['hard_limit_usd']);
    if (hardLimit == null) throw const ParseFailed('hard_limit_usd 缺失');
    // usage.total_usage 单位是「美分」
    final usedCents = parseNumber(usage['total_usage']) ?? 0;
    final used = usedCents / 100;
    return [
      QuotaWindow(
        id: '${accountId}_billing',
        accountId: accountId,
        metric: 'billing',
        kind: WindowKind.money,
        unit: 'USD',
        window: 'balance',
        limitValue: hardLimit,
        used: used,
        remaining: hardLimit - used,
        source: QuotaSource.relay,
        status: WindowStatus.ok,
      ),
    ];
  }

  static List<QuotaWindow> parseCredits(
    Map<String, dynamic> json,
    String accountId,
  ) {
    final data = json['data'];
    if (data is! Map) throw const ParseFailed('data 缺失');
    final total = parseNumber(data['total_credits']);
    if (total == null) throw const ParseFailed('total_credits 缺失');
    final used = parseNumber(data['total_usage']) ?? 0;
    return [
      QuotaWindow(
        id: '${accountId}_credits',
        accountId: accountId,
        metric: 'credits',
        kind: WindowKind.money,
        unit: 'USD',
        window: 'balance',
        limitValue: total,
        used: used,
        remaining: total - used,
        source: QuotaSource.relay,
        status: WindowStatus.ok,
      ),
    ];
  }
}