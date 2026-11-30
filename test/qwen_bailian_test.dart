import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/providers/qwen_bailian.dart';

void main() {
  group('阿里云签名', () {
    // 参考向量由 Python 独立算出：
    //   params 固定、secret = testsecret
    test('canonicalize 按 key 排序并编码', () {
      final c = AliyunRpc.canonicalize({
        'Action': 'QueryAccountBalance',
        'AccessKeyId': 'testid',
        'Timestamp': '2026-12-01T00:00:00Z',
      });
      expect(c,
          'AccessKeyId=testid&Action=QueryAccountBalance&Timestamp=2026-12-01T00%3A00%3A00Z');
    });

    test('签名与参考向量一致', () {
      final params = {
        'AccessKeyId': 'testid',
        'Action': 'QueryAccountBalance',
        'Format': 'JSON',
        'RegionId': 'cn-hangzhou',
        'SignatureMethod': 'HMAC-SHA1',
        'SignatureNonce': 'abc123',
        'SignatureVersion': '1.0',
        'Timestamp': '2026-12-01T00:00:00Z',
        'Version': '2017-12-14',
      };
      expect(AliyunRpc.sign(params, 'testsecret'), 'qHnZNWy9HhNdpEsklb0DUJ1hulc=');
    });

    test('特殊字符按 RFC3986 编码', () {
      expect(AliyunRpc.encode('a b'), 'a%20b');
      expect(AliyunRpc.encode("a'b"), 'a%27b');
      expect(AliyunRpc.encode('a*b'), 'a%2Ab');
      expect(AliyunRpc.encode('a+b'), 'a%2Bb');
    });
  });

  group('余额解析', () {
    test('取 AvailableAmount 与币种', () {
      final ws = BailianBalanceProvider.parseBalance({
        'Success': true,
        'Data': {'AvailableAmount': '123.45', 'Currency': 'CNY'},
      }, 'a1');
      expect(ws.single.remaining, 123.45);
      expect(ws.single.unit, 'CNY');
      expect(ws.single.kind.name, 'money');
    });

    test('Data 缺失抛 ParseFailed', () {
      expect(
        () => BailianBalanceProvider.parseBalance({'Success': true}, 'a1'),
        throwsA(isA<Exception>()),
      );
    });

    test('金额缺失抛 ParseFailed，不写 0', () {
      expect(
        () => BailianBalanceProvider.parseBalance({
          'Success': true,
          'Data': {'Currency': 'CNY'},
        }, 'a1'),
        throwsA(isA<Exception>()),
      );
    });
  });
}
