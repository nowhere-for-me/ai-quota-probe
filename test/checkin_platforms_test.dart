import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/checkin/models.dart';
import 'package:ai_quota/checkin/platform.dart';
import 'package:ai_quota/checkin/workbuddy.dart';
import 'package:ai_quota/core/models.dart';

class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);
  final Future<ResponseBody> Function(RequestOptions req) handler;
  final List<RequestOptions> seen = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? s, Future<void>? c) {
    seen.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody json(Object? body, {int status = 200}) => ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType]
      },
    );

Dio dio(FakeAdapter a) => Dio()..httpClientAdapter = a;

/// 造一个没过期的 JWT（内容不重要，只要结构与 exp）。
String jwt(Map<String, dynamic> payload) {
  String enc(Map<String, dynamic> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  final exp = DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch ~/ 1000;
  return '${enc({'alg': 'none'})}.${enc({...payload, 'exp': exp})}.sig';
}

Account acc(String platform) => Account(
      id: 'a1',
      platform: platform,
      label: '主号',
      authKind: AuthKind.apiKey,
      secretRef: 's1',
    );

void main() {
  group('WorkBuddy', () {
    final platform = WorkBuddyCheckin();
    final token = jwt({
      'sub': 'u1',
      'iss': 'https://www.codebuddy.cn/auth/realms/x',
    });

    test('JWT 校验：必须是三段', () {
      expect(platform.validateSecret('not-a-jwt'), isNotNull);
      expect(platform.validateSecret(token), isNull);
    });

    test('已签过就不再发领取请求', () async {
      final a = FakeAdapter((req) async {
        if (req.path.contains('checkin-activity-status')) {
          return json({'code': 0, 'data': {'today_checked_in': true, 'streak_days': 5}});
        }
        return json({'code': 0, 'data': {'credit': 100}});
      });
      final r = await platform.run(dio(a), acc('workbuddy'), token);
      expect(r.status, CheckinStatus.already);
      expect(a.seen.length, 1, reason: '已签就不该 POST daily-checkin');
    });

    test('未签则领取并带回积分与连签', () async {
      final a = FakeAdapter((req) async {
        if (req.path.contains('checkin-activity-status')) {
          return json({'code': 0, 'data': {'today_checked_in': false, 'streak_days': 3}});
        }
        return json({'code': 0, 'data': {'credit': 30}});
      });
      final r = await platform.run(dio(a), acc('workbuddy'), token);
      expect(r.status, CheckinStatus.ok);
      expect(r.gain, 30);
      expect(r.message, contains('连签 4 天'));
      expect(a.seen.length, 2);
    });

    test('400 + code 10001 归 already，不算失败', () async {
      final a = FakeAdapter((req) async {
        if (req.path.contains('checkin-activity-status')) {
          return json({'code': 0, 'data': {'today_checked_in': false}});
        }
        return json({'code': 10001, 'msg': '重复签到'}, status: 400);
      });
      final r = await platform.run(dio(a), acc('workbuddy'), token);
      expect(r.status, CheckinStatus.already);
    });

    test('探测失败或状态未知，只请求一次，绝不领取', () async {
      for (final body in [{'code': 1}, {'code': 0, 'data': {}}, {'code': 0, 'data': {'checked_in': 'unknown'}}]) {
        final a = FakeAdapter((_) async => json(body));
        final r = await platform.run(dio(a), acc('workbuddy'), token);
        expect(r.status, CheckinStatus.failed);
        expect(a.seen, hasLength(1));
      }
    });

    test('未授权的凭据域名不能接收 token', () async {
      final a = FakeAdapter((_) async => json({}));
      final r = await platform.run(dio(a), acc('workbuddy'), '{"token":"mock","domain":"other.invalid"}');
      expect(r.status, CheckinStatus.expired);
      expect(a.seen, isEmpty);
    });

    test('401 归 expired', () async {
      final a = FakeAdapter((_) async => json({'code': 401}, status: 401));
      final r = await platform.run(dio(a), acc('workbuddy'), token);
      expect(r.status, CheckinStatus.expired);
    });

    test('请求头带 X-User-Id / X-Domain', () async {
      final a = FakeAdapter((_) async => json({'code': 0, 'data': {}}));
      await platform.run(dio(a), acc('workbuddy'), token);
      final h = a.seen.first.headers;
      expect(h['X-User-Id'], 'u1');
      expect(h['X-Domain'], 'www.codebuddy.cn');
      expect('${h['Authorization']}', startsWith('Bearer '));
    });

    test('国际版 token 走 .ai 域名', () {
      final intl = jwt({'sub': 'u1', 'iss': 'https://www.codebuddy.ai/x'});
      expect(WorkBuddyCheckin.hostFor(intl), 'www.codebuddy.ai');
    });
  });

  test('findField 能穿透 data/result 信封', () {
    final nested = {
      'data': {
        'result': {'checked_in': true}
      }
    };
    expect(findField(nested, 'checked_in'), true);
  });
}