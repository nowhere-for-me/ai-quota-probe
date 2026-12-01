import 'package:ai_quota/core/errors.dart';
import 'package:ai_quota/providers/http.dart';
import 'package:ai_quota/providers/openrouter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('诊断不回显任何值、未知键名或文本正文', () {
    expect(redactSnippet({'data': 'private', 'private': true}), '字段：data');
    expect(redactSnippet('<html>private</html>'), isNot(contains('private')));
  });
  test('非有限数和缺失用量不产生余额', () {
    for (final value in [double.nan, 'Infinity', '-Infinity', '1e999']) {
      expect(parseNumber(value), isNull);
    }
    expect(() => OpenRouterProvider.parseCredits({'data': {'total_credits': 100}}, 'a'), throwsA(isA<ParseFailed>()));
  });
}
