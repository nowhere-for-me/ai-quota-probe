import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/checkin/workbuddy_oauth.dart';
import 'package:ai_quota/core/errors.dart';
import 'package:ai_quota/providers/workbuddy.dart';

void main() {
  group('凭据编解码', () {
    const cred = WorkBuddyCredential(
      accessToken: 'at-123',
      refreshToken: 'rt-456',
      uid: 'u-1',
      domain: 'www.codebuddy.cn',
      nickname: '绎者如歌',
    );

    test('encode → parse 往返一致', () {
      final back = WorkBuddyCredential.parse(cred.encode());
      expect(back.accessToken, 'at-123');
      expect(back.refreshToken, 'rt-456');
      expect(back.uid, 'u-1');
      expect(back.domain, 'www.codebuddy.cn');
      expect(back.nickname, '绎者如歌');
    });

    test('裸 token 也能解析（兼容早期手填）', () {
      final c = WorkBuddyCredential.parse('opaque-token-xyz');
      expect(c.accessToken, 'opaque-token-xyz');
      expect(c.domain, WorkBuddyOAuth.cnHost);
    });

    test('JWT 裸串能取出 sub 与域名', () {
      String enc(Map<String, dynamic> m) =>
          base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
      final jwt =
          '${enc({'alg': 'none'})}.${enc({'sub': 'user-9', 'iss': 'https://www.codebuddy.ai/auth/realms/x'})}.sig';
      final c = WorkBuddyCredential.parse(jwt);
      expect(c.uid, 'user-9');
      expect(c.domain, 'www.codebuddy.ai');
    });

    test('非 JSON 非 JWT 不崩', () {
      expect(WorkBuddyCredential.parse('').accessToken, '');
    });
  });

  group('积分包解析', () {
    Map<String, dynamic> envelope(List<Map<String, dynamic>> accounts) => {
          'code': 0,
          'data': {
            'Response': {
              'Data': {'Accounts': accounts}
            }
          }
        };

    test('Capacity + Cycle 都计入', () {
      final body = envelope([
        {
          'CapacitySizePrecise': 1000,
          'CapacityUsedPrecise': 200,
          'CapacityRemainPrecise': 800,
          'CycleCapacitySizePrecise': 500,
          'CycleCapacityUsedPrecise': 100,
          'CycleCapacityRemainPrecise': 400,
        },
      ]);
      final ws = WorkBuddyProvider.parseUserResource(body, 'a1');
      expect(ws.single.kind.name, 'credits');
      expect(ws.single.unit, '积分');
      expect(ws.single.remaining, 1200);
      expect(ws.single.limitValue, 1500);
      expect(ws.single.used, 300);
    });

    test('无关列表不是空账户，不会把故障写成 0', () {
      expect(
        () => WorkBuddyProvider.parseUserResource({'code': 0, 'warnings': []}, 'a1'),
        throwsA(isA<ParseFailed>()),
      );
      final body = {
        'warnings': [],
        ...envelope([{'CapacityRemain': '9'}]),
      };
      expect(WorkBuddyProvider.parseUserResource(body, 'a1').single.remaining, 9);
    });

    test('有包但无法识别剩余额度时不报零', () {
      expect(
        () => WorkBuddyProvider.parseUserResource(envelope([{'CapacitySize': 100}]), 'a1'),
        throwsA(isA<ParseFailed>()),
      );
      expect(
        () => WorkBuddyProvider.parseUserResource({'Accounts': ['bad']}, 'a1'),
        throwsA(isA<ParseFailed>()),
      );
    });

    test('空账号列表 → 剩余 0，不崩', () {
      final ws = WorkBuddyProvider.parseUserResource(envelope([]), 'a1');
      expect(ws.single.remaining, 0);
    });
  });
}
