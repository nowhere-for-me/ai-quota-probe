import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/core/errors.dart';
import 'package:ai_quota/core/models.dart';
import 'package:ai_quota/providers/registry.dart';
import 'package:ai_quota/providers/relay.dart';

Map<String, dynamic> j(String s) => jsonDecode(s) as Map<String, dynamic>;

void main() {
  test('new-api：quota ÷ 500000 = 美元', () {
    final ws = RelayProvider.parseNewApi(
      j('{"data":{"quota":250000000,"used_quota":50000000},"success":true}'),
      'r1',
    );
    expect(ws.single.unit, 'USD');
    expect(ws.single.remaining, closeTo(500, 1e-9));
    expect(ws.single.used, closeTo(100, 1e-9));
  });

  test('new-api：换算系数可改（各站不一样）', () {
    final ws = RelayProvider.parseNewApi(
      j('{"data":{"quota":1000}}'),
      'r1',
      quotaPerUnit: 100,
    );
    expect(ws.single.remaining, closeTo(10, 1e-9));
  });

  test('OpenAI 兼容账单：usage 单位是美分', () {
    final ws = RelayProvider.parseOpenAiBilling(
      j('{"hard_limit_usd":110.0}'),
      j('{"total_usage":1234}'),
      'r2',
    );
    expect(ws.single.limitValue, 110);
    expect(ws.single.used, closeTo(12.34, 1e-9));
    expect(ws.single.remaining, closeTo(97.66, 1e-9));
  });

  test('OpenRouter 风格 credits', () {
    final ws = RelayProvider.parseCredits(
      j('{"data":{"total_credits":100,"total_usage":32.5}}'),
      'r3',
    );
    expect(ws.single.remaining, closeTo(67.5, 1e-9));
  });

  test('字段缺失一律抛 ParseFailed', () {
    expect(() => RelayProvider.parseNewApi(j('{"data":{}}'), 'r1'),
        throwsA(isA<ParseFailed>()));
    expect(
        () => RelayProvider.parseOpenAiBilling(j('{}'), j('{}'), 'r2'),
        throwsA(isA<ParseFailed>()));
    expect(() => RelayProvider.parseCredits(j('{"data":{}}'), 'r3'),
        throwsA(isA<ParseFailed>()));
  });

  test('缺少已用量不能当作 0 而高估余额', () {
    for (final invalidUsage in [null, 'invalid']) {
      expect(
        () => RelayProvider.parseOpenAiBilling(
          {'hard_limit_usd': 100}, {'total_usage': invalidUsage}, 'r2',
        ),
        throwsA(isA<ParseFailed>()),
      );
      expect(
        () => RelayProvider.parseCredits({
          'data': {'total_credits': 100, 'total_usage': invalidUsage},
        }, 'r3'),
        throwsA(isA<ParseFailed>()),
      );
    }
    expect(RelayProvider.parseOpenAiBilling(
      {'hard_limit_usd': 10}, {'total_usage': 0}, 'r2',
    ).single.remaining, 10);
  });

  group('/usage（OpenAI 兼容中转）', () {
    test('billing.balance 优先', () {
      final ws = RelayProvider.parseUsage(
        {'billing': {'balance': 12.5}, 'balance': 99},
        'r1',
      );
      expect(ws.single.remaining, 12.5);
      expect(ws.single.unit, 'USD');
    });

    test('退回 balance 字段', () {
      final ws = RelayProvider.parseUsage({'balance': 7}, 'r1');
      expect(ws.single.remaining, 7);
    });

    test('都没有就抛错', () {
      expect(
        () => RelayProvider.parseUsage({'ok': true}, 'r1'),
        throwsA(isA<ParseFailed>()),
      );
    });
  });

  group('base URL 规范化', () {
    test('去掉尾部斜杠', () {
      expect(RelayProvider.normalizeBase('https://x.com/'), 'https://x.com');
      expect(RelayProvider.normalizeBase('https://x.com///'), 'https://x.com');
    });

    test('去掉用户顺手带的 /v1 与 /api', () {
      expect(RelayProvider.normalizeBase('https://x.com/v1'), 'https://x.com');
      expect(RelayProvider.normalizeBase('https://x.com/api'), 'https://x.com');
      expect(RelayProvider.normalizeBase('https://x.com/v1/'), 'https://x.com');
    });

    test('保留子路径', () {
      expect(RelayProvider.normalizeBase('https://x.com/relay'),
          'https://x.com/relay');
    });
  });

  test('注册表包含中转站，共 8 个', () {
    final r = buildDefaultRegistry();
    expect(r.length, 8);
    expect(r.byId('relay')!.authKind, AuthKind.relay);
  });
}