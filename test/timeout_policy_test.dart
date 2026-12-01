import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/core/errors.dart';
import 'package:ai_quota/providers/quota_provider.dart';

DioException ex(DioExceptionType t) =>
    DioException(requestOptions: RequestOptions(path: '/x'), type: t);

void main() {
  test('连不上 → 可重试', () {
    final e = translateDioError(ex(DioExceptionType.connectionError));
    expect(e, isA<NetworkError>());
    expect((e as NetworkError).retryable, isTrue);
  });

  test('响应超时 → 不重试（避免多等一个周期）', () {
    final e = translateDioError(ex(DioExceptionType.receiveTimeout));
    expect((e as NetworkError).retryable, isFalse);
  });

  test('发送超时 → 可重试', () {
    final e = translateDioError(ex(DioExceptionType.sendTimeout));
    expect((e as NetworkError).retryable, isTrue);
  });
}
