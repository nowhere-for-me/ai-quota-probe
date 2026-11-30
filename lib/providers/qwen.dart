import '../core/errors.dart';
import '../core/models.dart';
import 'http.dart';
import 'quota_provider.dart';

/// 千问（DashScope / 千问AI平台）API Key。
///
/// `sk-ws-…` / `sk-sp-…` 这类 Key 能调模型（`/compatible-mode/v1/models` 返回 200），
/// **但官方没有余额接口**：`/usage`、`/credits`、`/dashboard/billing` 一律 404。
/// 所以这里只做「连通性 + 模型数」，余额需在控制台看（或用网页会话读）。
class QwenProvider implements QuotaProvider {
  @override
  String get id => 'qwen';
  @override
  String get displayName => '千问（DashScope）';
  @override
  AuthKind get authKind => AuthKind.apiKey;
  @override
  List<String> get windowHints => ['models'];

  static const endpoint =
      'https://dashscope.aliyuncs.com/compatible-mode/v1/models';

  @override
  Future<List<QuotaWindow>> fetch(AccountCtx ctx) async {
    final json = await getJson(
      ctx.dio,
      endpoint,
      headers: {'Authorization': 'Bearer ${ctx.secret}'},
    );
    return parseModels(json, ctx.account.id);
  }

  static List<QuotaWindow> parseModels(
    Map<String, dynamic> json,
    String accountId,
  ) {
    final data = json['data'];
    if (data is! List) {
      throw ParseFailed('模型列表格式异常：${redactSnippet(json)}');
    }
    // 余额查不到，但至少确认 Key 有效；remaining 留 null，UI 显示「—」而不是 0
    return [
      QuotaWindow(
        id: '${accountId}_models',
        accountId: accountId,
        metric: 'models',
        kind: WindowKind.tokens,
        unit: 'models',
        window: 'balance',
        limitValue: data.length.toDouble(),
        used: null,
        remaining: null,
        source: QuotaSource.api,
        status: WindowStatus.unknown,
        confidence: Confidence.estimated,
      ),
    ];
  }
}
