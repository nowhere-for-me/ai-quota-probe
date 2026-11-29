import '../core/errors.dart';
import '../core/models.dart';
import 'http.dart';
import 'quota_provider.dart';

/// 硅基流动余额。
/// GET https://api.siliconflow.cn/v1/user/info
class SiliconFlowProvider implements QuotaProvider {
  @override
  String get id => 'siliconflow';
  @override
  String get displayName => '硅基流动';
  @override
  AuthKind get authKind => AuthKind.apiKey;
  @override
  List<String> get windowHints => ['balance'];

  @override
  Future<List<QuotaWindow>> fetch(AccountCtx ctx) async {
    final json = await getJson(
      ctx.dio,
      'https://api.siliconflow.cn/v1/user/info',
      headers: {'Authorization': 'Bearer ${ctx.secret}'},
    );
    return parseSiliconFlow(json, ctx.account.id);
  }

  static List<QuotaWindow> parseSiliconFlow(
    Map<String, dynamic> json,
    String accountId,
  ) {
    // 这家成功码是 20000，不是 0。
    final code = parseNumber(json['code']);
    if (code != null && code != 20000) {
      throw ParseFailed('返回码异常：${json['message'] ?? code}');
    }
    final data = json['data'];
    if (data is! Map) throw const ParseFailed('data 缺失');

    final total = parseNumber(data['totalBalance']);
    final balance = parseNumber(data['balance']);
    final charge = parseNumber(data['chargeBalance']);
    final remaining = total ?? balance ?? charge;
    if (remaining == null) throw const ParseFailed('余额字段缺失');

    return [
      QuotaWindow(
        id: '${accountId}_balance',
        accountId: accountId,
        metric: 'balance',
        kind: WindowKind.money,
        unit: 'CNY',
        window: 'balance',
        remaining: remaining,
        source: QuotaSource.api,
        status: WindowStatus.ok,
      ),
    ];
  }
}