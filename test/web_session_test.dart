import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/checkin/web_session.dart';

String wrap({required int status, required Object body}) => jsonEncode({
      'ok': true,
      'status': status,
      'body': jsonEncode(body),
    });

void main() {
  test('脚本里带 credentials: include', () {
    final s = buildFetchScript('/v2/billing/meter/daily-checkin');
    expect(s, contains('credentials: \'include\''));
    expect(s, contains('/v2/billing/meter/daily-checkin'));
    expect(s, contains("method: 'POST'"));
  });

  test('解析正常响应', () {
    final r = parseFetchResult(wrap(status: 200, body: {'code': 0}));
    expect(r.ok, isTrue);
    expect(r.status, 200);
    expect(r.body['code'], 0);
  });

  test('JS 抛错时 ok=false', () {
    final r = parseFetchResult(jsonEncode({'ok': false, 'error': 'CORS'}));
    expect(r.ok, isFalse);
    expect(r.error, contains('CORS'));
  });

  test('响应体不是 JSON 时不崩', () {
    final r = parseFetchResult(
        jsonEncode({'ok': true, 'status': 200, 'body': '<html>'}));
    expect(r.ok, isFalse);
    expect(r.status, 200);
  });

  group('状态判定', () {
    test('今日已签 → already', () {
      final r = parseFetchResult(wrap(
        status: 200,
        body: {'code': 0, 'data': {'today_checked_in': true}},
      ));
      expect(decideFromStatus(r), WebCheckinDecision.already);
    });

    test('未签 → needClaim', () {
      final r = parseFetchResult(wrap(
        status: 200,
        body: {'code': 0, 'data': {'today_checked_in': false}},
      ));
      expect(decideFromStatus(r), WebCheckinDecision.needClaim);
    });

    test('401 → expired', () {
      final r = parseFetchResult(wrap(status: 401, body: {'code': 401}));
      expect(decideFromStatus(r), WebCheckinDecision.expired);
    });

    test('未知状态或失败响应不能触发领取', () {
      for (final r in [
        wrap(status: 200, body: {'code': 0}),
        wrap(status: 429, body: {'checked_in': false}),
        wrap(status: 500, body: {'code': 0, 'checked_in': false}),
      ]) {
        expect(decideFromStatus(parseFetchResult(r)), WebCheckinDecision.failed);
      }
    });

    test('404 → noActivity', () {
      final r = parseFetchResult(wrap(status: 404, body: {}));
      expect(decideFromStatus(r), WebCheckinDecision.noActivity);
    });
  });

  group('领取结果', () {
    test('成功并带回积分', () {
      final r = readClaim(parseFetchResult(wrap(
        status: 200,
        body: {'code': 0, 'data': {'credit': 100}},
      )));
      expect(r.ok, isTrue);
      expect(r.gain, 100);
    });

    test('10001 归已签到', () {
      final r = readClaim(parseFetchResult(wrap(
        status: 400,
        body: {'code': 10001, 'msg': '重复签到'},
      )));
      expect(r.already, isTrue);
    });

    test('401 提示过期', () {
      final r = readClaim(parseFetchResult(wrap(status: 401, body: {})));
      expect(r.ok, isFalse);
      expect(r.message, contains('过期'));
    });
  });

  test('只有 WorkBuddy 配置了网页会话（Trae 已移除）', () {
    expect(webCheckinConfigs.containsKey('workbuddy'), isTrue);
    expect(webCheckinConfigs.containsKey('trae'), isFalse);
    final wb = webCheckinConfigs['workbuddy']!;
    expect(wb.statusPath, contains('checkin-activity-status'));
    expect(wb.claimPath, contains('daily-checkin'));
  });

  test('code 1001 视为未认证', () {
    final r = parseFetchResult(wrap(status: 200, body: {'code': 1001}));
    expect(decideFromStatus(r), WebCheckinDecision.expired);
  });

  group('积分读取', () {
    test('WorkBuddy 积分包', () {
      final r = parseFetchResult(wrap(status: 200, body: {
        'code': 0,
        'data': {
          'Response': {
            'Data': {
              'Accounts': [
                {
                  'CapacitySizePrecise': 1000,
                  'CapacityRemainPrecise': 600,
                }
              ]
            }
          }
        }
      }));
      final c = readCredits(r);
      expect(c.remaining, 600);
      expect(c.total, 1000);
    });

    test('读不到就返回 null，不瞎猜 0', () {
      final r = parseFetchResult(wrap(status: 200, body: {'code': 0}));
      expect(readCredits(r).remaining, isNull);
    });
  });
}
