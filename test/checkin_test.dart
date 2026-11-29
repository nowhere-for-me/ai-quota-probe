import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/checkin/json_path.dart';
import 'package:ai_quota/checkin/models.dart';
import 'package:ai_quota/checkin/queue.dart';
import 'package:ai_quota/checkin/runner.dart';

/// 可编程的假适配器：按请求路径返回预设响应，并记录调用。
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions req) handler;
  final List<String> calls = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    calls.add(Uri.parse(options.path).path);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonBody(Object? body, {int status = 200}) => ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

Dio dioWith(HttpClientAdapter adapter) => Dio()..httpClientAdapter = adapter;

void main() {
  group('JSON 路径', () {
    test('点号取值', () {
      final data = {
        'data': {
          'credits': 100,
          'nested': {'ok': true}
        }
      };
      expect(readJsonPath(data, r'$.data.credits'), 100);
      expect(readJsonPath(data, r'$.data.nested.ok'), true);
    });

    test('缺失返回 null，不抛异常', () {
      expect(readJsonPath({'a': 1}, r'$.b.c'), isNull);
      expect(readJsonPath(null, r'$.a'), isNull);
    });
  });

  group('Runner 五态', () {
    CheckinTask task({CheckinStatus? onTrue}) => CheckinTask(
          id: 't1',
          platform: 'mock',
          baseUrl: 'https://mock.local',
          steps: [
            CheckinStep(
              op: 'get',
              path: '/checkin',
              expect: const Expect(r'$.data.checkedToday', eq: true),
              onTrue: onTrue,
            ),
            CheckinStep(
              op: 'post',
              path: '/checkin',
              save: const {'gain': r'$.data.credits'},
            ),
          ],
        );

    test('先探后领：已领过就不发领取请求', () async {
      final adapter = FakeAdapter((req) async {
        if (req.method == 'GET') {
          return jsonBody({'data': {'checkedToday': true}});
        }
        return jsonBody({'data': {'credits': 999}});
      });
      final r = await CheckinRunner(dioWith(adapter)).run(task());
      expect(r.status, CheckinStatus.already);
      expect(adapter.calls.length, 1, reason: '已领过就不该再 POST');
    });

    test('未领过 → 领取成功并带回收益', () async {
      final adapter = FakeAdapter((req) async {
        if (req.method == 'GET') {
          return jsonBody({'data': {'checkedToday': false}});
        }
        return jsonBody({'data': {'credits': 100}});
      });
      final r = await CheckinRunner(dioWith(adapter)).run(task());
      expect(r.status, CheckinStatus.ok);
      expect(r.gain, 100);
      expect(adapter.calls.length, 2);
    });

    test('401 → 登录过期', () async {
      final adapter = FakeAdapter((_) async => jsonBody({'error': 'x'}, status: 401));
      final r = await CheckinRunner(dioWith(adapter)).run(task());
      expect(r.status, CheckinStatus.expired);
    });

    test('响应里出现 captcha → 需要人工', () async {
      final adapter = FakeAdapter(
          (_) async => jsonBody({'data': {'captcha_required': true}}));
      final r = await CheckinRunner(dioWith(adapter)).run(task());
      expect(r.status, CheckinStatus.captcha);
    });

    test('取消后不再继续下一步', () async {
      var cancelled = false;
      final adapter = FakeAdapter((req) async {
        cancelled = true; // 第一步之后就取消
        return jsonBody({'data': {'checkedToday': false}});
      });
      final r = await CheckinRunner(dioWith(adapter))
          .run(task(), isCancelled: () => cancelled);
      expect(r.status, CheckinStatus.cancelled);
      expect(adapter.calls.length, 1);
    });
  });

  group('串行队列', () {
    test('按顺序执行，取消后剩余标记 cancelled', () async {
      final order = <String>[];
      final adapter = FakeAdapter((req) async {
        order.add(Uri.parse(req.path).path);
        return jsonBody({'data': {'checkedToday': false, 'credits': 1}});
      });
      final runner = CheckinRunner(dioWith(adapter));
      final queue = CheckinQueue(runner);
      final tasks = [
        for (var i = 0; i < 3; i++)
          CheckinTask(
            id: 't$i',
            platform: 'mock',
            baseUrl: 'https://mock.local',
            steps: [
              const CheckinStep(op: 'get', path: '/a'),
              CheckinStep(op: 'post', path: '/b', save: const {'gain': r'$.data.credits'}),
            ],
          ),
      ];
      final results = await queue.runAll(tasks);
      expect(results.length, 3);
      expect(results.every((r) => r.status == CheckinStatus.ok), isTrue);
      // 严格串行：a,b,a,b,a,b
      expect(order, ['/a', '/b', '/a', '/b', '/a', '/b']);
    });

    test('取消是粘性的：开跑前取消 → 全部 cancelled，且不发请求', () async {
      final adapter = FakeAdapter((_) async => jsonBody({}));
      final queue = CheckinQueue(CheckinRunner(dioWith(adapter)));
      queue.cancel();
      final results = await queue.runAll([
        CheckinTask(
          id: 'x',
          platform: 'm',
          baseUrl: 'https://m',
          steps: const [CheckinStep(op: 'get', path: '/x')],
        ),
      ]);
      expect(results.single.status, CheckinStatus.cancelled);
      expect(adapter.calls, isEmpty);

      // reset 之后可以重新跑
      queue.reset();
      final again = await queue.runAll([
        CheckinTask(
          id: 'x',
          platform: 'm',
          baseUrl: 'https://m',
          steps: const [CheckinStep(op: 'get', path: '/x')],
        ),
      ]);
      expect(again.single.status, CheckinStatus.ok);
      expect(adapter.calls.length, 1);
    });
  });
}