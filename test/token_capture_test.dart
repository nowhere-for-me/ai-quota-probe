import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/checkin/token_capture.dart';

String fakeJwt(String payloadHint) {
  // 三段 base64url 形状即可，内容不重要
  return 'eyJhbGciOiJub25lIn0.${payloadHint}eyJzdWIiOiJ1MSJ9.c2lnbmF0dXJl';
}

void main() {
  test('解析 cookie 字符串', () {
    final m = parseCookies('a=1; b=2; c=; broken; d=x=y');
    expect(m['a'], '1');
    expect(m['b'], '2');
    expect(m['c'], '');
    expect(m['d'], 'x=y');
    expect(m.containsKey('broken'), isFalse);
  });

  test('从 localStorage 找出 token 键并排序优先', () {
    final token = fakeJwt('abc');
    final r = analyzeCapture(
      storage: {'access_token': token, 'theme': 'dark', 'uid': '42'},
      cookieHeader: '',
    );
    expect(r.credentials, isNotEmpty);
    expect(r.credentials.first.from, 'localStorage.access_token');
    expect(r.credentials.first.token, token);
  });

  test('token 藏在 JSON 大字段里也能挖出来', () {
    final token = fakeJwt('xyz');
    final r = analyzeCapture(
      storage: {'auth': '{"token":"$token","exp":123}'},
      cookieHeader: '',
    );
    expect(r.credentials.map((c) => c.token), contains(token));
  });

  test('从 cookie 里找 token', () {
    final token = fakeJwt('ck');
    final r = analyzeCapture(
      storage: {},
      cookieHeader: 'session=abc; token=$token; other=1',
    );
    expect(r.credentials, hasLength(1));
    expect(r.credentials.first.from, startsWith('Cookie.'));
  });

  test('识别 deviceId 与 refreshToken', () {
    final r = analyzeCapture(
      storage: {
        'access_token': fakeJwt('a'),
        'device_id': '123456789012345',
        'refresh_token': 'rt-xyz',
      },
      cookieHeader: '',
    );
    expect(r.deviceId, '123456789012345');
    expect(r.credentials.first.refreshToken, 'rt-xyz');
  });

  test('没有 JWT 时返回空，不瞎猜', () {
    final r = analyzeCapture(
      storage: {'theme': 'dark', 'uid': '42'},
      cookieHeader: 'a=1; b=2',
    );
    expect(r.credentials, isEmpty);
  });

  test('重复 token 去重', () {
    final t = fakeJwt('dup');
    final r = analyzeCapture(
      storage: {'access_token': t, 'id_token': t},
      cookieHeader: '',
    );
    expect(r.credentials, hasLength(1));
  });

  test('带来源前缀的键，来源标签不重复叠加', () {
    final t = fakeJwt('pre');
    final r = analyzeCapture(
      storage: {'sessionStorage.kc-token': '{"access_token":"$t"}'},
      cookieHeader: '',
    );
    expect(r.credentials.first.from, 'sessionStorage.kc-token');
  });

  test('sessionStorage 里的 Keycloak token 能被识别', () {
    final t = fakeJwt('kc');
    // keycloak-js 会把整个 token 对象塞进一个键
    final r = analyzeCapture(
      storage: {
        'sessionStorage.keycloak-token':
            '{"access_token":"$t","refresh_token":"rt-1","expires_in":300}',
      },
      cookieHeader: '',
    );
    expect(r.credentials.map((c) => c.token), contains(t));
    expect(r.credentials.first.refreshToken, 'rt-1');
  });

  test('候选上限 10 条', () {
    final storage = {
      for (var i = 0; i < 20; i++) 'token_$i': fakeJwt('p$i'),
    };
    final r = analyzeCapture(storage: storage, cookieHeader: '');
    expect(r.credentials.length, lessThanOrEqualTo(10));
  });
}
