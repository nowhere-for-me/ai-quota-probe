import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import '../core/errors.dart';
import '../core/models.dart';
import 'http.dart';
import 'quota_provider.dart';

/// 阿里云 RPC 风格签名（BSS OpenAPI 用）。
///
/// 步骤：参数按 key 排序 → RFC3986 编码拼成 canonicalized →
/// `GET&%2F&<encode(canonicalized)>` → HMAC-SHA1(secret + "&") → base64。
class AliyunRpc {
  static const endpoint = 'https://business.aliyuncs.com/';

  /// RFC3986：先 percent-encode，再把 `+` 还原成 `%20`，并编码 `!'()*`。
  static String encode(String v) => Uri.encodeComponent(v)
      .replaceAll('+', '%20')
      .replaceAll('!', '%21')
      .replaceAll("'", '%27')
      .replaceAll('(', '%28')
      .replaceAll(')', '%29')
      .replaceAll('*', '%2A');

  static String canonicalize(Map<String, String> params) {
    final keys = params.keys.toList()..sort();
    return keys.map((k) => '${encode(k)}=${encode(params[k]!)}').join('&');
  }

  static String sign(
    Map<String, String> params,
    String accessKeySecret, {
    String method = 'GET',
  }) {
    final canonical = canonicalize(params);
    final stringToSign = '$method&${encode('/')}&${encode(canonical)}';
    final hmac = Hmac(sha1, utf8.encode('$accessKeySecret&'));
    return base64Encode(hmac.convert(utf8.encode(stringToSign)).bytes);
  }

  /// 组装最终请求 URL（含签名）。
  static Uri buildUri({
    required Map<String, String> params,
    required String accessKeySecret,
  }) {
    final sig = sign(params, accessKeySecret);
    final canonical = canonicalize({...params, 'Signature': sig});
    return Uri.parse('$endpoint?$canonical');
  }
}

/// 千问 · 百炼（阿里云 Model Studio）账户余额。
///
/// 用 RAM 的 AccessKey 调 BSS `QueryAccountBalance`，拿到的是**账户可用余额（人民币）**。
/// 这不是「Token Plan 订阅额度」——那个只能控制台登录态或官方 CLI 取。
class BailianBalanceProvider implements QuotaProvider {
  @override
  String get id => 'qwen-bailian';
  @override
  String get displayName => '千问 · 百炼余额';
  @override
  AuthKind get authKind => AuthKind.apiKey;
  @override
  List<String> get windowHints => ['balance'];

  @override
  Future<List<QuotaWindow>> fetch(AccountCtx ctx) async {
    final secret = (ctx.secret ?? '').trim();
    if (secret.startsWith('sk-')) {
      throw const ParseFailed(
        '这是 DashScope 模型 API Key，查不了余额。'
        '要查百炼账户余额，请填阿里云 RAM 的「AccessKeyId:AccessKeySecret」。',
      );
    }
    final parts = secret.split(':');
    if (parts.length != 2 || parts[0].isEmpty || parts[1].isEmpty) {
      throw const ParseFailed(
        '格式应为 AccessKeyId:AccessKeySecret（中间是英文冒号，两段都要填）。'
        '在阿里云控制台「AccessKey 管理」里创建。',
      );
    }
    final ak = parts[0];
    final sk = parts[1];

    final uri = AliyunRpc.buildUri(
      accessKeySecret: sk,
      params: {
        'AccessKeyId': ak,
        'Action': 'QueryAccountBalance',
        'Format': 'JSON',
        'RegionId': 'cn-hangzhou',
        'SignatureMethod': 'HMAC-SHA1',
        'SignatureNonce':
            DateTime.now().microsecondsSinceEpoch.toRadixString(16),
        'SignatureVersion': '1.0',
        'Timestamp': _isoUtc(DateTime.now()),
        'Version': '2017-12-14',
      },
    );

    final Response<dynamic> res;
    try {
      res = await ctx.dio.get<dynamic>(
        uri.toString(),
        options: Options(
          responseType: ResponseType.json,
          validateStatus: (_) => true,
          receiveTimeout: const Duration(seconds: 15),
          sendTimeout: const Duration(seconds: 15),
        ),
      );
    } on DioException {
      throw const NetworkError();
    }
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw const AuthExpired('AccessKey 无效或没有权限');
    }
    final body = res.data is Map
        ? Map<String, dynamic>.from(res.data as Map)
        : <String, dynamic>{};
    if (res.statusCode != 200 || body['Success'] == false) {
      throw ParseFailed(
        '百炼返回：${body['Message'] ?? body['Code'] ?? 'HTTP ${res.statusCode}'}',
      );
    }
    return parseBalance(body, ctx.account.id);
  }

  static num? _findNumber(Object? node, String key, [int depth = 0]) {
    if (depth > 5) return null;
    if (node is num) return node;
    if (node is String) return null;
    if (node is! Map) return null;
    for (final e in node.entries) {
      if (e.key.toString().toLowerCase() == key) {
        final v = e.value;
        if (v is num) return v;
        return double.tryParse('$v');
      }
    }
    for (final v in node.values) {
      final found = _findNumber(v, key, depth + 1);
      if (found != null) return found;
    }
    return null;
  }

  static String? _findString(Object? node, String key, [int depth = 0]) {
    if (depth > 5 || node is! Map) return null;
    for (final e in node.entries) {
      if (e.key.toString().toLowerCase() == key && e.value is String) {
        return e.value as String;
      }
    }
    for (final v in node.values) {
      final found = _findString(v, key, depth + 1);
      if (found != null) return found;
    }
    return null;
  }

  static String _isoUtc(DateTime t) {
    final u = t.toUtc();
    String p(int n) => n.toString().padLeft(2, '0');
    return '${u.year}-${p(u.month)}-${p(u.day)}T'
        '${p(u.hour)}:${p(u.minute)}:${p(u.second)}Z';
  }

  static List<QuotaWindow> parseBalance(
    Map<String, dynamic> body,
    String accountId,
  ) {
    // 不同版本的 BSS 响应层级不一样，递归找字段
    final amount = (_findNumber(body, 'availableamount') ??
            _findNumber(body, 'availablecashamount'))
        ?.toDouble();
    if (amount == null) {
      throw ParseFailed('AvailableAmount 缺失：${redactSnippet(body)}');
    }
    final currency = _findString(body, 'currency') ?? 'CNY';
    return [
      QuotaWindow(
        id: '${accountId}_balance',
        accountId: accountId,
        metric: 'balance',
        kind: WindowKind.money,
        unit: currency,
        window: 'balance',
        remaining: amount,
        source: QuotaSource.api,
        status: WindowStatus.ok,
      ),
    ];
  }
}
