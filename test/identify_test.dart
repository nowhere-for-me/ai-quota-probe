import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/providers/identify.dart';

class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.okHost);
  final String okHost;
  final List<String> seen = [];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) {
    seen.add(o.uri.host);
    final ok = o.uri.host == okHost;
    return Future.value(ResponseBody.fromString(
      jsonEncode(ok ? {'ok': 1} : {'error': 'bad key'}),
      ok ? 200 : 401,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType]
      },
    ));
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('命中 200 的平台', () async {
    final a = FakeAdapter('api.deepseek.com');
    final r = await identifyKey(Dio()..httpClientAdapter = a, 'sk-test');
    expect(r, isNotNull);
    expect(r!.probe.id, 'deepseek');
    expect(describeIdentify(r), contains('DeepSeek'));
  });

  test('千问能识别（用模型接口验 Key）', () async {
    final a = FakeAdapter('dashscope.aliyuncs.com');
    final r = await identifyKey(Dio()..httpClientAdapter = a, 'sk-qwen');
    expect(r!.probe.id, 'qwen');
    expect(r.probe.supported, isTrue);
    expect(describeIdentify(r), contains('千问'));
  });

  test('都不匹配返回 null，不瞎猜', () async {
    final a = FakeAdapter('nowhere.local');
    final r = await identifyKey(Dio()..httpClientAdapter = a, 'sk-bad');
    expect(r, isNull);
    expect(describeIdentify(r), contains('没识别出来'));
  });

  test('空 Key 直接返回 null，不发请求', () async {
    final a = FakeAdapter('api.deepseek.com');
    final r = await identifyKey(Dio()..httpClientAdapter = a, '  ');
    expect(r, isNull);
    expect(a.seen, isEmpty);
  });
}
