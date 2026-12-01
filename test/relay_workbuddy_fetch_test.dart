import 'dart:convert';
import 'dart:typed_data';

import 'package:ai_quota/core/errors.dart';
import 'package:ai_quota/core/models.dart';
import 'package:ai_quota/providers/quota_provider.dart';
import 'package:ai_quota/providers/relay.dart';
import 'package:ai_quota/providers/workbuddy.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

// The adapter never opens a socket and the account has no secret.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.reply);
  final ResponseBody Function(RequestOptions) reply;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return reply(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int status, Map<String, dynamic> data) =>
    ResponseBody.fromString(jsonEncode(data), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });

AccountCtx _ctx(_Adapter adapter, {String? base}) {
  final dio = Dio()..httpClientAdapter = adapter;
  addTearDown(() => dio.close(force: true));
  return AccountCtx(
    dio: dio,
    account: Account(
      id: 'fixture',
      platform: base == null ? 'workbuddy' : 'relay',
      label: 'fixture',
      authKind: base == null ? AuthKind.session : AuthKind.relay,
      secretRef: '',
      baseUrl: base,
    ),
  );
}

void main() {
  for (final base in [
    'https://api.f-api.site',
    'https://relay.invalid/tenant/api',
    'https://relay.invalid/tenant/v1',
  ]) {
    test('直接按配置 baseURL 查询 $base/usage', () async {
      final adapter = _Adapter((o) => o.uri.toString() == '$base/usage'
          ? _json(200, {'billing': {'balance': '12.50'}})
          : _json(404, {}));
      final ws = await RelayProvider().fetch(_ctx(adapter, base: '$base/'));
      expect(ws.single.remaining, 12.5);
      expect(ws.single.unit, 'USD');
      expect(adapter.requests.single.uri.toString(), '$base/usage');
    });
  }

  test('已知 F-API 被限流时不再探测其他接口', () async {
    final adapter = _Adapter((_) => _json(429, {}));
    await expectLater(
      RelayProvider().fetch(_ctx(adapter, base: 'https://api.f-api.site/v1')),
      throwsA(isA<RateLimited>()),
    );
    expect(adapter.requests.single.uri.path, '/v1/usage');
  });

  test('版本路径不存在仍兼容旧 /usage，不重复请求', () async {
    final adapter = _Adapter((o) => o.uri.path == '/relay/usage'
        ? _json(200, {'billing': {'balance': 0}})
        : _json(404, {}));
    final ws = await RelayProvider().fetch(
      _ctx(adapter, base: 'https://relay.invalid/relay/v1/'),
    );
    expect(ws.single.remaining, 0);
    final paths = adapter.requests.map((o) => o.uri.path).toList();
    expect(paths.first, '/relay/v1/usage');
    expect(paths.last, '/relay/usage');
    expect(paths.toSet().length, paths.length);
  });

  test('一般站点仍优先 new-api 并按站点系数换算', () async {
    final adapter = _Adapter((o) => switch (o.uri.path) {
          '/api/status' => _json(200, {'data': {'quota_per_unit': 100}}),
          '/api/user/self' => _json(200, {'data': {'quota': 500}}),
          _ => _json(404, {}),
        });
    final ws = await RelayProvider().fetch(_ctx(adapter, base: 'https://relay.invalid'));
    expect(ws.single.remaining, 5);
    expect(adapter.requests.map((o) => o.uri.path), ['/api/status', '/api/user/self']);
  });

  test('不安全的导入地址在任何请求前拒绝', () async {
    final adapter = _Adapter((_) => _json(200, {}));
    for (final base in ['http://relay.invalid', 'https://relay.invalid/?x=1']) {
      await expectLater(RelayProvider().fetch(_ctx(adapter, base: base)),
          throwsA(isA<ParseFailed>()));
    }
    expect(adapter.requests, isEmpty);
  });

  for (final entry in {
    DioExceptionType.receiveTimeout: false,
    DioExceptionType.connectionTimeout: true,
    DioExceptionType.sendTimeout: true,
    DioExceptionType.connectionError: true,
  }.entries) {
    test('WorkBuddy ${entry.key.name} → retryable=${entry.value}', () async {
      final adapter = _Adapter((o) => throw DioException(requestOptions: o, type: entry.key));
      await expectLater(WorkBuddyProvider().fetch(_ctx(adapter)),
          throwsA(isA<NetworkError>().having((e) => e.retryable, 'retryable', entry.value)));
      expect(adapter.requests.single.method, 'POST');
    });
  }

  for (final entry in <int, Matcher>{
    401: isA<AuthExpired>(), 403: isA<AuthExpired>(),
    429: isA<RateLimited>(), 503: isA<Blocked>(), 404: isA<ParseFailed>(),
  }.entries) {
    test('WorkBuddy HTTP ${entry.key} 按统一状态码分类', () async {
      final adapter = _Adapter((_) => _json(entry.key, {}));
      await expectLater(WorkBuddyProvider().fetch(_ctx(adapter)), throwsA(entry.value));
    });
  }
}
