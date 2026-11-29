import '../core/errors.dart';
import '../core/models.dart';
import 'http.dart';
import 'quota_provider.dart';

/// DeepSeek 开放平台余额。
/// GET https://api.deepseek.com/user/balance
class DeepSeekProvider implements QuotaProvider {
  @override
  String get id => 'deepseek';
  @override
  String get displayName => 'DeepSeek';
  @override
  AuthKind get authKind => AuthKind.apiKey;
  @override
  List<String> get windowHints => ['balance'];

  @override
  Future<List<QuotaWindow>> fetch(AccountCtx ctx) async {
    final json = await getJson(
      ctx.dio,
      'https://api.deepseek.com/user/balance',
      headers: {
        'Authorization': 'Bearer ${ctx.secret}',
        'Accept': 'application/json',
      },
    );
    return parseDeepSeek(json, ctx.account.id);
  }

  /// 纯解析，便于 fixture 测试。
  static List<QuotaWindow> parseDeepSeek(Map<String, dynamic> json, String accountId) {
    final infos = json['balance_infos'];
    if (infos is! List || infos.isEmpty) {
      throw const ParseFailed('balance_infos 缺失');
    }
    final out = <QuotaWindow>[];
    for (var i = 0; i < infos.length; i++) {
      final info = infos[i];
      if (info is! Map) continue;
      final currency = (info['currency'] as String?) ?? 'CNY';
      final total = parseNumber(info['total_balance']);
      if (total == null) continue;
      out.add(QuotaWindow(
        id: '${accountId}_balance_$i',
        accountId: accountId,
        metric: 'balance',
        kind: WindowKind.money,
        unit: currency,
        window: 'balance',
        remaining: total,
        source: QuotaSource.api,
        confidence: Confidence.exact,
        status: WindowStatus.ok,
      ));
    }
    if (out.isEmpty) throw const ParseFailed('没有可解析的余额');
    return out;
  }
}