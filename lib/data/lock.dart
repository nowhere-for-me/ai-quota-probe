import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// 应用密码（用于保护 API 管理页）。
///
/// 只存 `salt` + `sha256(salt:passcode)`，不存明文；改了密码就换新盐。
/// 这是本地防护，不是加密保险箱——真正的凭据在 Keystore 里。
class PasscodeHasher {
  PasscodeHasher({Random? random}) : _random = random ?? Random.secure();

  final Random _random;

  static const _iterations = 12000;

  String newSalt() =>
      base64Encode(List<int>.generate(16, (_) => _random.nextInt(256)));

  /// PBKDF2 太重，这里用「盐 + 多次迭代 sha256」——本地 4~6 位数字密码足够，
  /// 且不会因为一次校验让界面卡顿。
  String hash(String passcode, String salt) {
    var digest = sha256.convert(utf8.encode('$salt:$passcode')).bytes;
    for (var i = 1; i < _iterations; i++) {
      digest = sha256.convert([...digest, ...utf8.encode(salt)]).bytes;
    }
    return base64Encode(digest);
  }

  bool verify(String passcode, String salt, String expected) =>
      hash(passcode, salt) == expected;
}

/// 把凭据变成可展示的掩码：只留头尾，中间用 …。
String maskSecret(String secret) {
  final s = secret.trim();
  if (s.isEmpty) return '（空）';
  if (s.startsWith('{')) return '（已保存登录凭据）';
  if (s.length <= 10) return '${s.substring(0, 1)}…';
  return '${s.substring(0, 6)}…${s.substring(s.length - 4)}';
}
