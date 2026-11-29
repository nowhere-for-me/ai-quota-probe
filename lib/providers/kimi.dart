import '../core/errors.dart';
import '../core/models.dart';
import 'http.dart';
import 'quota_provider.dart';

/// Kimi / 月之暗面 余额。
/// GET https://api.moonshot.cn/v1/users/me/balance
class KimiProvider implements QuotaProvider {
  @override
  String get id => 'kimi';
  @override
  String get displayName => 'Kimi';
  @override
  AuthKind get authKind => AuthKind.apiKey;
  @override
  List<String> get windowHints => ['balance'];

  @override
  Future<List<QuotaWindow>> fetch(AccountCtx ctx) async {
    final json = await getJson(
      ctx.dio,
      'https://api.moonshot.cn/v1/users/me/balance',
      headers: {'Authorization': 'Bearer ${ctx.secret}'},
    );
    return parseKimi(json, ctx.account.id);
  }

  static List<QuotaWindow> parseKimi(Map<String, dynamic> json, String accountId) {
    final data = json['data'];
    if (data is! Map) throw const ParseFailed('data 缺失');

    final available = parseNumber(data['available_balance']);
    if (available == null) throw const ParseFailed('available_balance 缺失');

    final cash = parseNumber(data['cash_balance']);
    final voucher = parseNumber(data['voucher_balance']);

    return [
      QuotaWindow(
        id: '${accountId}_balance',
        accountId: accountId,
        metric: 'balance',
        kind: WindowKind.money,
        unit: 'CNY',
        window: 'balance',
        remaining: available,
        source: QuotaSource.api,
        status: WindowStatus.ok,
      ),
      if (cash != null || voucher != null)
        QuotaWindow(
          id: '${accountId}_balance_split',
          accountId: accountId,
          metric: 'balance_split',
          kind: WindowKind.money,
          unit: 'CNY',
          window: 'balance',
          remaining: (cash ?? 0) + (voucher ?? 0),
          source: QuotaSource.api,
          status: WindowStatus.ok,
        ),
    ];
  }
}