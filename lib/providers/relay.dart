import 'package:dio/dio.dart';

import '../core/credential_endpoint.dart';
import '../core/errors.dart';
import '../core/models.dart';
import '../checkin/json_path.dart';
import 'http.dart';
import 'quota_provider.dart';

/// 通用中转站。
///
/// 只读余额，**不做转发**——它不是网关，只是一个数据源。
/// 依次尝试 new-api / one-api、F-API 风格的 {baseURL}/usage、
/// OpenAI 兼容账单和 OpenRouter 风格的 credits 接口。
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
    return _siteRoot(_configuredBase(raw));
  }

  static String _siteRoot(Uri base) {
    final path = base.path.replaceFirst(
      RegExp(r'/(v1|api)$', caseSensitive: false),
      '',
    );
    return base.replace(path: path).toString();
  }

  static Uri _configuredBase(String raw) {
    final uri = credentialEndpoint(raw);
    if (uri == null) {
      throw const ParseFailed('中转站 baseUrl 无效');
    }
    return uri.replace(path: uri.path.replaceFirst(RegExp(r'/+$'), ''));
  }

  @override
  Future<List<QuotaWindow>> fetch(AccountCtx ctx) async {
    final base = ctx.account.baseUrl;
    if (base == null || base.trim().isEmpty) {
      throw const ParseFailed('中转站缺少 baseUrl');
    }
    final configured = _configuredBase(base);
    final root = _siteRoot(configured);
    final headers = <String, String>{
      if (ctx.secret?.isNotEmpty == true) 'Authorization': 'Bearer ${ctx.secret}',
    };
    // 已知 F-API 只查询它声明的接口；鉴权/限流/超时不要被回退掩盖。
    if (configured.host == 'api.f-api.site') {
      try {
        final json = await getJson(ctx.dio, '$configured/usage', headers: headers);
        return parseUsage(json, ctx.account.id);
      } on ParseFailed {
        throw const ParseFailed('F-API /usage 未返回有效余额');
      }
    }

    final failures = <String>[];
    Future<List<QuotaWindow>?> tryUsage(String url) async {
      try {
        final json = await getJson(ctx.dio, url, headers: headers);
        return parseUsage(json, ctx.account.id);
      } on ProviderError catch (e) {
        failures.add('/usage: ${e.runtimeType}');
        return null;
      }
    }

    // 未知站点的 /api、/v1 可能是真正的挂载路径，不要先剥掉。
    if (configured.toString() != root) {
      final windows = await tryUsage('$configured/usage');
      if (windows != null) return windows;
    }

    var unit = ctx.account.quotaPerUnit ?? defaultQuotaPerUnit;

    // 先探一下站点信息：能读到 quota_per_unit 就用它校准换算系数
    final probe = await _probeStatus(ctx.dio, root, headers);
    if (probe != null) {
      final detected = parseNumber(probe['quota_per_unit']);
      if (ctx.account.quotaPerUnit == null && detected != null && detected > 0) {
        unit = detected;
      }
    }

    // 1. new-api / one-api
    try {
      final json = await getJson(ctx.dio, '$root/api/user/self', headers: headers);
      return parseNewApi(json, ctx.account.id, quotaPerUnit: unit);
    } on ProviderError catch (e) {
      failures.add('/api/user/self: ${e.runtimeType}');
    }

    // 保留旧部署的站点根 /usage 回退；同一地址不重复查。
    final windows = await tryUsage('$root/usage');
    if (windows != null) return windows;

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
      failures.add('/v1/dashboard/billing: ${e.runtimeType}');
    }

    // 4. OpenRouter 风格
    try {
      final json = await getJson(ctx.dio, '$root/v1/credits', headers: headers);
      return parseCredits(json, ctx.account.id);
    } on ProviderError catch (e) {
      failures.add('/v1/credits: ${e.runtimeType}');
    }

    // 只保留尝试的接口名和错误类型，不回显自定义 URL 或响应内容。
    throw ParseFailed(
      '余额接口都没匹配上\n${failures.join('\n')}',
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
    final usedCents = parseNumber(usage['total_usage']);
    if (usedCents == null) throw const ParseFailed('total_usage 缺失');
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
    throw const ParseFailed('余额字段缺失或不是数字');
  }

  static List<QuotaWindow> parseCredits(
    Map<String, dynamic> json,
    String accountId,
  ) {
    final data = json['data'];
    if (data is! Map) throw const ParseFailed('data 缺失');
    final total = parseNumber(data['total_credits']);
    if (total == null) throw const ParseFailed('total_credits 缺失');
    final used = parseNumber(data['total_usage']);
    if (used == null) throw const ParseFailed('total_usage 缺失');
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