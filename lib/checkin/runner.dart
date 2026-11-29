import 'package:dio/dio.dart';

import '../core/errors.dart';
import 'json_path.dart';
import 'models.dart';

/// 执行一个签到任务。串行、可取消、失败不重试风控类错误。
class CheckinRunner {
  CheckinRunner(this.dio);

  final Dio dio;

  /// 哪些响应特征算「要人工过验证码」。
  static const captchaMarkers = ['captcha', 'verify_code', 'need_verify', '滑块'];

  Future<CheckinResult> run(
    CheckinTask task, {
    Map<String, String> Function()? headers,
    bool Function()? isCancelled,
  }) async {
    for (final step in task.steps) {
      if (isCancelled?.call() ?? false) {
        return const CheckinResult(CheckinStatus.cancelled);
      }

      final res = await _send(task, step, headers);
      if (res == null) {
        return const CheckinResult(CheckinStatus.failed, message: '请求失败');
      }

      final code = res.statusCode ?? 0;
      if (code == 401 || code == 403) {
        return const CheckinResult(CheckinStatus.expired);
      }
      if (code == 429) {
        return const CheckinResult(CheckinStatus.blocked, message: '被限流');
      }
      if (code != 200) {
        return CheckinResult(CheckinStatus.failed, message: 'HTTP $code');
      }

      final data = res.data;
      if (_looksLikeCaptcha(data)) {
        return const CheckinResult(CheckinStatus.captcha);
      }

      if (step.expect != null) {
        final actual = readJsonPath(data, step.expect!.jsonPath);
        if (step.expect!.matches(actual)) {
          return CheckinResult(
            step.onTrue ?? CheckinStatus.already,
            message: '${step.expect!.jsonPath} 命中',
          );
        }
      }

      // 最后一步：从响应里取收益
      if (step == task.steps.last && step.save != null) {
        final gainRaw = readJsonPath(data, step.save!['gain'] ?? '');
        final gain = gainRaw is num ? gainRaw.toDouble() : null;
        return CheckinResult(CheckinStatus.ok, gain: gain);
      }
    }
    return const CheckinResult(CheckinStatus.ok);
  }

  Future<Response<dynamic>?> _send(
    CheckinTask task,
    CheckinStep step,
    Map<String, String> Function()? extraHeaders,
  ) async {
    final url = '${task.baseUrl}${step.path}';
    final headers = <String, String>{
      'Accept': 'application/json',
      ...?extraHeaders?.call(),
      ...step.headers,
    };
    try {
      return await dio.request<dynamic>(
        url,
        data: step.body,
        options: Options(
          method: step.op.toUpperCase(),
          headers: headers,
          responseType: ResponseType.json,
          validateStatus: (_) => true,
          receiveTimeout: const Duration(seconds: 15),
          sendTimeout: const Duration(seconds: 15),
        ),
      );
    } on DioException catch (e) {
      // 网络类失败重试一次；风控/鉴权类不重试
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.connectionError) {
        try {
          await Future<void>.delayed(const Duration(seconds: 2));
          return await dio.request<dynamic>(
            url,
            data: step.body,
            options: Options(
              method: step.op.toUpperCase(),
              headers: headers,
              responseType: ResponseType.json,
              validateStatus: (_) => true,
            ),
          );
        } on DioException {
          return null;
        }
      }
      return null;
    }
  }

  static bool _looksLikeCaptcha(Object? data) {
    final text = data?.toString().toLowerCase() ?? '';
    return captchaMarkers.any(text.contains);
  }
}

/// 把 ProviderError 映射成签到结论（供上层复用）。
CheckinStatus checkinStatusFor(ProviderError e) => switch (e) {
      AuthExpired() => CheckinStatus.expired,
      Blocked() => CheckinStatus.blocked,
      RateLimited() => CheckinStatus.blocked,
      _ => CheckinStatus.failed,
    };