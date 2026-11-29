import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/core/models.dart';
import 'package:ai_quota/providers/deepseek.dart';
import 'package:ai_quota/providers/quota_provider.dart';

/// 真网络冒烟测试。默认跳过，只有设置环境变量才跑：
///   DEEPSEEK_KEY=sk-xxx flutter test test/live_deepseek_test.dart
/// CI 不跑；Key 永远不进仓库。
void main() {
  final key = Platform.environment['DEEPSEEK_KEY'] ?? '';
  final skip = key.isEmpty;

  test('真实调用 DeepSeek 余额接口并解析', () async {
    final ctx = AccountCtx(
      account: const Account(
        id: 'live',
        platform: 'deepseek',
        label: 'live',
        authKind: AuthKind.apiKey,
        secretRef: 'none',
      ),
      dio: Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
      )),
      secret: key,
    );
    final ws = await DeepSeekProvider().fetch(ctx);
    expect(ws, isNotEmpty);
    expect(ws.first.kind, WindowKind.money);
    expect(ws.first.unit, 'CNY');
    expect(ws.first.remaining, isNotNull);
    expect(ws.first.remaining! >= 0, isTrue);
    // ignore: avoid_print
    print('live balance = ${ws.first.remaining} ${ws.first.unit}');
  }, skip: skip ? '未设置 DEEPSEEK_KEY' : false);
}