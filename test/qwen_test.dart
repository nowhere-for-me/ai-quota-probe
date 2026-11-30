import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/core/errors.dart';
import 'package:ai_quota/providers/qwen.dart';

void main() {
  test('模型列表能解析，余额留 null 不写 0', () {
    final ws = QwenProvider.parseModels({
      'object': 'list',
      'data': [
        {'id': 'qwen3-coder-flash'},
        {'id': 'qwen3-max'},
      ],
    }, 'a1');
    expect(ws.single.limitValue, 2);
    expect(ws.single.remaining, isNull, reason: '查不到余额就不该编一个数');
    expect(ws.single.status.name, 'unknown');
  });

  test('格式异常带原文片段', () {
    try {
      QwenProvider.parseModels({'ok': true}, 'a1');
      fail('应当抛错');
    } on ParseFailed catch (e) {
      expect(e.message, contains('ok'));
    }
  });
}
