import '../core/errors.dart';
import '../core/models.dart';
import 'http.dart';
import 'quota_provider.dart';

/// OpenRouter：
/// - 账户总 credits 需要 provisioning key：GET /api/v1/credits
/// - 普通 key 只能看自己那把：GET /api/v1/auth/key
///
/// 先试 credits，失败再退到 auth/key。
class OpenRouterProvider implements QuotaProvider {
  @override
  String get id => 'openrouter';
  @override
  String get displayName => 'OpenRouter';
  @override
  AuthKind get authKind => AuthKind.apiKey;
  @override
  List<String> get windowHints => ['credits'];

  @override
  Future<List<QuotaWindow>> fetch(AccountCtx ctx) async {
    final headers = {
      'Authorization': 'Bearer ${ctx.secret}',
      'HTTP-Referer': 'https://github.com/nowhere-for-me/ai-quota-probe',
      'X-Title': 'AI Quota',
    };
    ProviderError? firstError;
    try {
      final json = await getJson(
        ctx.dio,
        'https://openrouter.ai/api/v1/credits',
        headers: headers,
      );
      return parseCredits(json, ctx.account.id);
    } on ProviderError catch (e) {
      firstError = e;
    }

    try {
      final json = await getJson(
        ctx.dio,
        'https://openrouter.ai/api/v1/auth/key',
        headers: headers,
      );
      return parseKey(json, ctx.account.id);
    } on ProviderError {
      // 两个都失败时抛出更早的那个（通常是权限问题）
      throw firstError;
    }
  }

  static List<QuotaWindow> parseCredits(Map<String, dynamic> json, String accountId) {
    final data = json['data'];
    if (data is! Map) throw const ParseFailed('data 缺失');
    final total = parseNumber(data['total_credits']);
    final usage = parseNumber(data['total_usage']);
    if (total == null) throw const ParseFailed('total_credits 缺失');
    if (usage == null) throw const ParseFailed('total_usage 缺失或无效');
    final used = usage;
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
        source: QuotaSource.api,
        status: WindowStatus.ok,
      ),
    ];
  }

  static List<QuotaWindow> parseKey(Map<String, dynamic> json, String accountId) {
    final data = json['data'];
    if (data is! Map) throw const ParseFailed('data 缺失');
    final used = parseNumber(data['usage']);
    if (used == null) throw const ParseFailed('usage 缺失或无效');
    final limit = parseNumber(data['limit']); // 免费 key 可能没有上限
    return [
      QuotaWindow(
        id: '${accountId}_key_usage',
        accountId: accountId,
        metric: 'key_usage',
        kind: WindowKind.money,
        unit: 'USD',
        window: 'balance',
        limitValue: limit,
        used: used,
        remaining: limit == null ? null : limit - used,
        source: QuotaSource.api,
        status: WindowStatus.ok,
      ),
    ];
  }
}