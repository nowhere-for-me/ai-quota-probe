import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/backup/backup.dart';
import 'package:ai_quota/data/secrets.dart';

void main() {
  group('备份', () {
    final svc = BackupService();
    const payload = <String, Object?>{
      'accounts': [
        {'id': 'a1', 'platform': 'deepseek'},
      ],
      'secrets': {'secret_a1': 'sk-very-secret'},
      'settings': {'fx.usd': '7.2'},
    };

    test('往返一致且不泄露明文', () async {
      final raw = await svc.exportJson(password: 'p@ss', payload: payload);
      expect(raw.contains('sk-very-secret'), isFalse);
      expect(raw.contains('deepseek'), isFalse);

      final back = await svc.importJson(raw: raw, password: 'p@ss');
      expect((back['secrets'] as Map)['secret_a1'], 'sk-very-secret');
      expect((back['settings'] as Map)['fx.usd'], '7.2');
    });

    test('口令错误要报错且不能返回数据', () async {
      final raw = await svc.exportJson(password: 'right', payload: payload);
      await expectLater(
        svc.importJson(raw: raw, password: 'wrong'),
        throwsA(isA<BackupException>()),
      );
    });

    test('篡改密文会被 GCM 校验拦住', () async {
      final raw = await svc.exportJson(password: 'right', payload: payload);
      final body = jsonDecode(raw) as Map<String, Object?>;
      final bytes = base64Decode(body['payload'] as String);
      bytes[0] = bytes[0] ^ 0xFF;
      body['payload'] = base64Encode(bytes);
      await expectLater(
        svc.importJson(raw: jsonEncode(body), password: 'right'),
        throwsA(isA<BackupException>()),
      );
    });

    test('空口令也允许（不强制，但行为要一致）', () async {
      final raw = await svc.exportJson(password: '', payload: payload);
      final back = await svc.importJson(raw: raw, password: '');
      expect(back['accounts'], isA<List>());
    });
  });

  test('MemorySecretStore 增删查', () async {
    final s = MemorySecretStore();
    expect(await s.read('k'), isNull);
    await s.write('k', 'v');
    expect(await s.read('k'), 'v');
    await s.delete('k');
    expect(await s.read('k'), isNull);
  });
}