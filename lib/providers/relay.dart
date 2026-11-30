import 'package:dio/dio.dart';

import '../core/errors.dart';
import '../core/models.dart';
import '../checkin/json_path.dart';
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

  /// 规范化 base URL：去尾部斜杠，并去掉用户常顺手带上的 `/v1`、`/api`。
  ///
  /// 不然 `https://x.com/v1` + `/v1/dashboard/...` 会拼成 `/v1/v1/...`，全线 404。
  static String normalizeBase(String raw) {
    var s = raw.trim();
    s = s.replaceAll(RegExp(r'/+$'), '');
    s = s.replaceAll(RegExp(r'/(v1|api)$', caseSensitive: false), '');
    return s;
  }

  @override
  Future<List<QuotaWindow>> fetch(AccountCtx ctx) async {
    final base = ctx.account.baseUrl;
    if (base == null || base.trim().isEmpty) {
      throw const ParseFailed('中转站缺少 baseUrl');
    }
    final root = normalizeBase(base);
    final headers = {'Authorization': 'Bearer ${ctx.secret}'};
    var unit = ctx.account.quotaPerUnit ?? defaultQuotaPerUnit;

    // 先探一下站点信息：能读到 quota_per_unit 就用它校准换算系数
    final probe = await _probeStatus(ctx.dio, root, headers);
    if (probe != null) {
      final detected = parseNumber(probe['quota_per_unit']);
      if (ctx.account.quotaPerUnit == null && detected != null && detected > 0) {
        unit = detected;
      }
    }

    final failures = <String>[];

    // 1. new-api / one-api
    try {
      final json = await getJson(ctx.dio, '$root/api/user/self', headers: headers);
      return parseNewApi(json, ctx.account.id, quotaPerUnit: unit);
    } on ProviderError catch (e) {
      failures.add('/api/user/self: ${e.message}');
    }

    // 2. OpenAI 兼容中转的简化约定：GET /usage → billing.balance
    try {
      final json = await getJson(ctx.dio, '$root/usage', headers: headers);
      return parseUsage(json, ctx.account.id);
    } on ProviderError catch (e) {
      failures.add('/usage: ${e.message}');
    }

    // 3. OpenAI 兼容账单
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
    } on ProviderError catch (e) {
      failures.add('/v1/dashboard/billing: ${e.message}');
    }

    // 4. OpenRouter 风格
    try {
      final json = await getJson(ctx.dio, '$root/v1/credits', headers: headers);
      return parseCredits(json, ctx.account.id);
    } on ProviderError catch (e) {
      failures.add('/v1/credits: ${e.message}');
    }

    // 全都失败：把每个候选的结果带出来，用户能直接看出是 401 还是 404
    throw ParseFailed(
      '三种余额接口都没匹配上（$root）\n${failures.join('\n')}',
    );
  }

  /// 站点公开信息（new-api 的 /api/status）。读不到不算失败。
  Future<Map<String, dynamic>?> _probeStatus(
    Dio dio,
    String root,
    Map<String, String> headers,
  ) async {
    for (final path in const ['/api/status', '/api/status/']) {
      try {
        final json = await getJson(dio, '$root$path', headers: headers);
        final data = json['data'];
        if (data is Map) return Map<String, dynamic>.from(data);
      } catch (_) {
        // 忽略：这只是锦上添花
      }
    }
    return null;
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

  /// OpenAI 兼容中转的 `/usage`：余额在 `billing.balance`。
  ///
  /// 字段名各家略不同，按可能性从高到低找（F-API 用 billing.balance）。
  static List<QuotaWindow> parseUsage(
    Map<String, dynamic> json,
    String accountId,
  ) {
    const candidates = [
      'billing.balance',
      'balance',
      'billing.remaining',
      'remaining',
      'data.balance',
      'data.remaining',
    ];
    for (final path in candidates) {
      final v = parseNumber(readJsonPath(json, path));
      if (v != null) {
        return [
          QuotaWindow(
            id: '${accountId}_usage',
            accountId: accountId,
            metric: 'balance',
            kind: WindowKind.money,
            unit: 'USD',
            window: 'balance',
            remaining: v,
            source: QuotaSource.relay,
            status: WindowStatus.ok,
          ),
        ];
      }
    }
    throw ParseFailed('余额字段没找到：${redactSnippet(json)}');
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