import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import '../core/errors.dart';
import '../core/models.dart';
import 'models.dart';

/// 一个可签到的平台。
///
/// 与额度 provider 分开：签到依赖的凭据形态（JWT / cookie）与额度接口不同，
/// 而且两个平台的协议都带「设备号派生」「先探后领」这类平台特有逻辑，
/// 塞进通用 DSL 反而更难读。
abstract class CheckinPlatform {
  String get provider;
  String get displayName;

  /// 是否已经用真实账号验证过。未验证的会在 UI 上明确标注。
  bool get verified;

  /// 网页登录入口（用于 App 内 WebView 登录并抓取凭据）。
  String get loginUrl;

  /// 本地快速校验凭据形状（不发网络请求）。返回 null 表示通过，否则返回原因。
  String? validateSecret(String secret);

  /// 执行签到。实现方负责「先探后领」，不可重复领取。
  Future<CheckinResult> run(
    Dio dio,
    Account account,
    String secret, {
    bool Function()? isCancelled,
  });
}

/// JWT 负载解码。不是 JWT 就返回 null。
Map<String, dynamic>? decodeJwt(String token) {
  final parts = token.split('.');
  if (parts.length != 3) return null;
  try {
    final norm = base64Url.normalize(parts[1]);
    final raw = utf8.decode(base64Url.decode(norm));
    final map = jsonDecode(raw);
    return map is Map<String, dynamic> ? map : null;
  } catch (_) {
    return null;
  }
}

/// 按 uid 确定性派生一串伪随机字节：同一账号每次结果相同，
/// 不同账号互不相同（避免「每次请求换一台设备」的风控特征）。
List<int> seededBytes(String uid, String salt, int n) {
  final out = <int>[];
  var counter = 0;
  while (out.length < n) {
    out.addAll(sha256.convert(utf8.encode('$salt:$uid:$counter')).bytes);
    counter++;
  }
  return out.take(n).toList();
}

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toString().padLeft(2, '0')).join();

/// 由 16 字节生成 UUID v4 形状。
String seededUuid(String uid, String salt) {
  final b = seededBytes(uid, salt, 16);
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = _hex(b);
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20, 32)}';
}

String randomHex(int bytes) {
  final r = Random.secure();
  return _hex(List<int>.generate(bytes, (_) => r.nextInt(256)));
}

/// 统一的 POST + JSON 解析：把 HTTP/解析错误映射成 [ProviderError]。
Future<Map<String, dynamic>> postJson(
  Dio dio,
  String url, {
  required Map<String, String> headers,
  Object? body,
  bool Function()? isCancelled,
}) async {
  if (isCancelled?.call() ?? false) {
    throw const NetworkError('已取消');
  }
  final Response<dynamic> res;
  try {
    res = await dio.post<dynamic>(
      url,
      data: body ?? const {},
      options: Options(
        headers: headers,
        followRedirects: false,
        responseType: ResponseType.json,
        validateStatus: (_) => true,
        receiveTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 15),
      ),
    );
  } on DioException catch (e) {
    throw switch (e.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.connectionError =>
        const NetworkError(),
      _ => const NetworkError(),
    };
  }
  final code = res.statusCode ?? 0;
  if (code == 401 || code == 403) throw const AuthExpired();
  if (code == 429) throw const RateLimited();

  final data = res.data;
  if (data is Map<String, dynamic>) {
    return {...data, '_http': code};
  }
  if (data is String && data.isNotEmpty) {
    try {
      final m = jsonDecode(data);
      if (m is Map<String, dynamic>) return {...m, '_http': code};
    } catch (_) {}
  }
  throw ParseFailed('响应不是 JSON（HTTP $code）');
}

int httpStatus(Map<String, dynamic> json) => (json['_http'] as int?) ?? 0;

/// 业务码：`code` / `error_code` 都见过。
int? bizCode(Map<String, dynamic> json) {
  final v = json['code'] ?? json['error_code'] ?? json['errno'];
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v);
  return null;
}

String bizMessage(Map<String, dynamic> json) =>
    (json['msg'] ?? json['message'] ?? json['error'] ?? '').toString();

/// 在 data / result 里找字段，最多下钻 3 层（两个平台的响应都会套信封）。
Object? findField(Object? obj, String key, [int depth = 0]) {
  if (obj is! Map || depth > 3) return null;
  if (obj.containsKey(key)) return obj[key];
  for (final k in const ['data', 'result', 'Result', 'Response']) {
    final found = findField(obj[k], key, depth + 1);
    if (found != null) return found;
  }
  return null;
}

bool isAlreadyMessage(String msg) =>
    RegExp(r'已签到|签到过|重复签到|already|repeat', caseSensitive: false)
        .hasMatch(msg);