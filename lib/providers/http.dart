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

/// 把响应片段压成一行并脱敏，用于错误信息（日志里能看，但不泄露凭据）。
String redactSnippet(Object? raw, {int max = 160}) {
  var s = (raw ?? '').toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  s = s.replaceAll(RegExp(r'sk-[A-Za-z0-9_-]{6,}'), 'sk-***');
  s = s.replaceAll(RegExp(r'Bearer\s+[A-Za-z0-9._-]{8,}'), 'Bearer ***');
  s = s.replaceAll(RegExp(r'eyJ[A-Za-z0-9._-]{20,}'), '<jwt>');
  return s.length > max ? '${s.substring(0, max)}…' : s;
}

/// 宽松的数字解析：兼容 12 / 12.5 / "12.50" 三种写法。
double? parseNumber(Object? v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.trim());
  return null;
}