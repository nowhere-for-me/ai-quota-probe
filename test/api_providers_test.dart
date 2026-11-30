import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/core/errors.dart';
import 'package:ai_quota/core/models.dart';
import 'package:ai_quota/providers/deepseek.dart';
import 'package:ai_quota/providers/kimi.dart';
import 'package:ai_quota/providers/openrouter.dart';
import 'package:ai_quota/providers/registry.dart';
import 'package:ai_quota/providers/siliconflow.dart';

Map<String, dynamic> j(String s) => jsonDecode(s) as Map<String, dynamic>;

void main() {
  group('DeepSeek', () {
    const ok = '''
    {"is_available":true,"balance_infos":[
      {"currency":"CNY","total_balance":"110.00","granted_balance":"10.00","topped_up_balance":"100.00"}]}
    ''';

    test('解析余额与币种', () {
      final ws = DeepSeekProvider.parseDeepSeek(j(ok), 'a1');
      expect(ws, hasLength(1));
      expect(ws.first.remaining, 110.0);
      expect(ws.first.unit, 'CNY');
      expect(ws.first.kind, WindowKind.money);
      expect(ws.first.status, WindowStatus.ok);
      expect(ws.first.source, QuotaSource.api);
    });

    test('缺字段要抛 ParseFailed，而不是返回 0', () {
      expect(
        () => DeepSeekProvider.parseDeepSeek(j('{"is_available":false}'), 'a1'),
        throwsA(isA<ParseFailed>()),
      );
    });

    test('空列表也抛错', () {
      expect(
        () => DeepSeekProvider.parseDeepSeek(j('{"balance_infos":[]}'), 'a1'),
        throwsA(isA<ParseFailed>()),
      );
    });
  });

  group('Kimi', () {
    const ok = '''
    {"code":0,"status":true,"data":{
      "available_balance":49.58,"voucher_balance":0,"cash_balance":49.58}}
    ''';

    test('主余额 49.58', () {
      final ws = KimiProvider.parseKimi(j(ok), 'a2');
      expect(ws.first.remaining, closeTo(49.58, 1e-9));
      expect(ws.first.unit, 'CNY');
      expect(ws.length, 2); // 主余额 + 现金/代金券拆分
    });

    test('data 缺失抛错', () {
      expect(
        () => KimiProvider.parseKimi(j('{"code":0}'), 'a2'),
        throwsA(isA<ParseFailed>()),
      );
    });
  });

  group('硅基流动', () {
    const ok = '''
    {"code":20000,"message":"OK","data":{
      "id":"u1","balance":"88.88","chargeBalance":"80.00","totalBalance":"88.88"}}
    ''';

    test('成功码 20000', () {
      final ws = SiliconFlowProvider.parseSiliconFlow(j(ok), 'a3');
      expect(ws.single.remaining, closeTo(88.88, 1e-9));
      expect(ws.single.unit, 'CNY');
    });

    test('错误码 20012 抛 ParseFailed', () {
      final bad = j('{"code":20012,"message":"Token is invalid.","data":null}');
      expect(
        () => SiliconFlowProvider.parseSiliconFlow(bad, 'a3'),
        throwsA(isA<ParseFailed>()),
      );
    });
  });

  group('OpenRouter', () {
    test('credits：上限 100、已用 32.5、剩余 67.5', () {
      final ws = OpenRouterProvider.parseCredits(
        j('{"data":{"total_credits":100,"total_usage":32.5}}'),
        'a4',
      );
      expect(ws.single.limitValue, 100);
      expect(ws.single.used, 32.5);
      expect(ws.single.remaining, 67.5);
      expect(ws.single.remainingRatio, closeTo(0.675, 1e-9));
    });

    test('普通 key：没有上限时 remaining 为 null（不画进度条）', () {
      final ws = OpenRouterProvider.parseKey(
        j('{"data":{"label":"sk-or-x","usage":1.5,"limit":null}}'),
        'a4',
      );
      expect(ws.single.used, 1.5);
      expect(ws.single.remaining, isNull);
      expect(ws.single.remainingRatio, isNull);
    });
  });

  test('默认注册表有 8 个平台且不重复', () {
    final r = buildDefaultRegistry();
    expect(r.length, 8);
    expect(r.byId('relay'), isNotNull);
    expect(r.byId('workbuddy'), isNotNull);
    expect(r.byId('deepseek')!.displayName, 'DeepSeek');
    expect(r.byId('kimi'), isNotNull);
    expect(r.byId('siliconflow'), isNotNull);
    expect(r.byId('openrouter'), isNotNull);
    // 中转站与 WorkBuddy 不是 apiKey 形态，单独断言
    for (final p in r.all.where((p) => p.id != 'relay' && p.id != 'workbuddy')) {
      expect(p.windowHints, isNotEmpty);
      expect(p.authKind, AuthKind.apiKey);
    }
    expect(r.byId('relay')!.authKind, AuthKind.relay);
    expect(r.byId('workbuddy')!.authKind, AuthKind.session);
  });
}