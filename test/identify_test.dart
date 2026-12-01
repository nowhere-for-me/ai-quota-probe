import 'package:ai_quota/providers/identify.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only distinctive prefixes produce an offline hint, not verification', () {
    expect(identifyKey(' sk-or-v1-demo '), 'OpenRouter');
    expect(identifyKey('sk-ws-example'), contains('千问'));
    expect(identifyKey('sk-sp-example'), contains('千问'));
    expect(describeIdentify(identifyKey('sk-or-v1-demo')), contains('未联网验证'));
  });

  test('generic keys, JWTs, RAM pairs and login bundles remain unattributed', () {
    for (final example in ['sk-ambiguous', 'eyJ.fake.jwt', 'id:secret',
      '{"access_token":"sk-or-v1-fake"}', '', 'sk-or-v1-', 'sk-ws-a:b']) {
      final hint = identifyKey(example);
      expect(hint, isNull);
      expect(describeIdentify(hint), contains('手动选择'));
    }
  });
}
