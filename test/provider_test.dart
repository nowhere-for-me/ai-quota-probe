import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/core/errors.dart';
import 'package:ai_quota/core/models.dart';
import 'package:ai_quota/providers/quota_provider.dart';

class FakeProvider implements QuotaProvider {
  @override
  String get id => 'fake';
  @override
  String get displayName => '假平台';
  @override
  AuthKind get authKind => AuthKind.apiKey;
  @override
  List<String> get windowHints => ['balance'];

  @override
  Future<List<QuotaWindow>> fetch(AccountCtx ctx) async => [
        QuotaWindow(
          id: '${ctx.account.id}_balance',
          accountId: ctx.account.id,
          metric: 'balance',
          kind: WindowKind.money,
          unit: 'CNY',
          window: 'balance',
          remaining: 12.34,
        ),
      ];
}

class BrokenProvider extends FakeProvider {
  @override
  String get id => 'broken';

  @override
  Future<List<QuotaWindow>> fetch(AccountCtx ctx) async =>
      throw const ParseFailed('balance field missing');
}

AccountCtx ctxFor(String id) => AccountCtx(
      account: Account(
        id: id,
        platform: 'fake',
        label: 't',
        authKind: AuthKind.apiKey,
        secretRef: 'secret_$id',
      ),
      dio: Dio(),
      secret: 'sk-test',
    );

void main() {
  test('注册表：注册、查找、重复注册报错', () {
    final r = ProviderRegistry([FakeProvider()]);
    expect(r.length, 1);
    expect(r.byId('fake')!.displayName, '假平台');
    expect(r.byId('missing'), isNull);
    expect(() => r.register(FakeProvider()), throwsStateError);
  });

  test('provider 正常返回窗口', () async {
    final r = ProviderRegistry([FakeProvider()]);
    final ws = await r.byId('fake')!.fetch(ctxFor('a1'));
    expect(ws, hasLength(1));
    expect(ws.first.remaining, 12.34);
    expect(ws.first.accountId, 'a1');
    // 没有上限就不该有比例（UI 据此不画进度条）
    expect(ws.first.remainingRatio, isNull);
  });

  test('失败必须抛错，而不是返回空列表', () async {
    final p = BrokenProvider();
    await expectLater(p.fetch(ctxFor('a1')), throwsA(isA<ParseFailed>()));
  });

  test('状态码映射', () {
    expect(errorForStatus(401), isA<AuthExpired>());
    expect(errorForStatus(403), isA<AuthExpired>());
    expect(errorForStatus(429), isA<RateLimited>());
    expect(errorForStatus(503), isA<Blocked>());
    expect(errorForStatus(200), isA<ParseFailed>());
  });

  test('Dio 异常映射', () {
    final timeout = DioException(
      requestOptions: RequestOptions(path: '/x'),
      type: DioExceptionType.connectionTimeout,
    );
    expect(translateDioError(timeout), isA<NetworkError>());

    final unauthorized = DioException(
      requestOptions: RequestOptions(path: '/x'),
      type: DioExceptionType.badResponse,
      response: Response<dynamic>(
        requestOptions: RequestOptions(path: '/x'),
        statusCode: 401,
      ),
    );
    expect(translateDioError(unauthorized), isA<AuthExpired>());
  });

  test('每种错误都有人话提示', () {
    for (final e in <ProviderError>[
      const AuthExpired(),
      const RateLimited(),
      const Blocked(),
      const ParseFailed(),
      const NetworkError(),
    ]) {
      expect(e.userHint, isNotEmpty);
    }
  });
}