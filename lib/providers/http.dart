import 'package:dio/dio.dart';

import '../core/errors.dart';
import 'quota_provider.dart';

/// 统一 GET JSON：非 200 一律翻译成 [ProviderError]，不返回半成品。
Future<Map<String, dynamic>> getJson(
  Dio dio,
  String url, {
  Map<String, String>? headers,
}) async {
  final Response<dynamic> res;
  try {
    res = await dio.get<dynamic>(
      url,
      options: Options(
        headers: headers,
        followRedirects: false,
        responseType: ResponseType.json,
        // 让 4xx 也走正常返回，便于按状态码映射错误
        validateStatus: (_) => true,
        receiveTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 15),
      ),
    );
  } on DioException catch (e) {
    throw translateDioError(e);
  }

  final code = res.statusCode ?? 0;
  if (code != 200) throw errorForStatus(code);

  final data = res.data;
  if (data is Map<String, dynamic>) return data;
  if (data is String) {
    throw ParseFailed('响应不是 JSON：${redactSnippet(data)}');
  }
  throw ParseFailed('响应类型异常：${data.runtimeType}');
}

/// 诊断只公布已知字段名；任意字段名、正文、值都可能含个人信息。
String redactSnippet(Object? raw, {int max = 160}) {
  const safeFields = {'ok', 'code', 'data', 'status', 'error', 'message',
    'Accounts', 'AvailableAmount', 'balance', 'remaining', 'billing', 'usage'};
  if (raw is Map) {
    final known = safeFields.where(raw.containsKey).join(', ');
    return known.isEmpty ? '对象（无已知字段）' : '字段：$known';
  }
  return raw is String ? '文本（${raw.length} 字符）' : '非对象响应';
}

/// 宽松的数字解析：兼容 12 / 12.5 / "12.50" 三种写法。
double? parseNumber(Object? v) {
  final n = v is num ? v.toDouble() : v is String ? double.tryParse(v.trim()) : null;
  return n != null && n.isFinite ? n : null;
}