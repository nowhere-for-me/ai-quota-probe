import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/data/lock.dart';
import 'package:ai_quota/data/memory_repo.dart';
import 'package:ai_quota/data/secrets.dart';
import 'package:ai_quota/providers/quota_provider.dart';
import 'package:ai_quota/state/app_state.dart';

void main() {
  group('密码', () {
    test('同密码同盐结果稳定，不同盐不同', () {
      final h = PasscodeHasher();
      final salt = h.newSalt();
      final other = h.newSalt();
      expect(h.hash('1234', salt), h.hash('1234', salt));
      expect(h.hash('1234', salt), isNot(h.hash('1234', other)));
    });

    test('错误密码验不过', () {
      final h = PasscodeHasher();
      final salt = h.newSalt();
      final hash = h.hash('1234', salt);
      expect(h.verify('1234', salt, hash), isTrue);
      expect(h.verify('1235', salt, hash), isFalse);
    });

    test('不存明文', () {
      final h = PasscodeHasher();
      final hash = h.hash('1234', h.newSalt());
      expect(hash.contains('1234'), isFalse);
    });
  });

  group('设置/校验/清除', () {
    late AppState state;
    setUp(() {
      state = AppState(
        repo: MemoryRepo(),
        secrets: MemorySecretStore(),
        registry: ProviderRegistry(),
      );
    });

    test('设置后 hasPasscode 为真，校验通过', () async {
      expect(state.hasPasscode, isFalse);
      await state.setPasscode('8888');
      expect(state.hasPasscode, isTrue);
      expect(await state.verifyPasscode('8888'), isTrue);
      expect(await state.verifyPasscode('0000'), isFalse);
    });

    test('重启后仍记得（落库）', () async {
      await state.setPasscode('8888');
      await state.load();
      expect(state.hasPasscode, isTrue);
      expect(await state.verifyPasscode('8888'), isTrue);
    });

    test('清除后不再要求密码', () async {
      await state.setPasscode('8888');
      await state.clearPasscode();
      expect(state.hasPasscode, isFalse);
      expect(await state.verifyPasscode('8888'), isFalse);
    });

    test('改密码后旧密码失效', () async {
      await state.setPasscode('1111');
      await state.setPasscode('2222');
      expect(await state.verifyPasscode('1111'), isFalse);
      expect(await state.verifyPasscode('2222'), isTrue);
    });
  });

  group('凭据掩码', () {
    test('长串只留头尾', () {
      expect(maskSecret('sk-abcdefghijklmn'), 'sk-abc…klmn');
    });
    test('短串只留首字符', () {
      expect(maskSecret('abcd'), 'a…');
    });
    test('JSON 凭据不展示内容', () {
      expect(maskSecret('{"token":"abc"}'), '（已保存登录凭据）');
    });
    test('空值', () {
      expect(maskSecret(''), '（空）');
      expect(maskSecret('   '), '（空）');
    });
  });
}
