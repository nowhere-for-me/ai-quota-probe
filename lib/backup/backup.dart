import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// 备份格式：口令 → PBKDF2 → AES-256-GCM。
///
/// 文件里不含明文凭据；口令丢失不可恢复（这是刻意的）。
class BackupService {
  static const format = 'ai-quota-backup';
  static const version = 1;
  static const _iterations = 20000;

  BackupService({Random? random}) : _random = random ?? Random.secure();

  final Random _random;
  final _aes = AesGcm.with256bits();
  final _pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: _iterations,
    bits: 256,
  );

  Future<SecretKey> _derive(String password, List<int> salt) => _pbkdf2.deriveKey(
        secretKey: SecretKey(utf8.encode(password)),
        nonce: salt,
      );

  /// `payload` 是任意 JSON 可序列化结构（账号 + 凭据 + 设置）。
  Future<String> exportJson({
    required String password,
    required Map<String, Object?> payload,
  }) async {
    final salt = List<int>.generate(16, (_) => _random.nextInt(256));
    final nonce = List<int>.generate(12, (_) => _random.nextInt(256));
    final key = await _derive(password, salt);
    final box = await _aes.encrypt(
      utf8.encode(jsonEncode(payload)),
      secretKey: key,
      nonce: nonce,
    );
    final body = {
      'format': format,
      'version': version,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'kdf': {
        'algo': 'pbkdf2-hmac-sha256',
        'iterations': _iterations,
        'salt': base64Encode(salt),
      },
      'cipher': {
        'algo': 'aes-256-gcm',
        'nonce': base64Encode(box.nonce),
        'mac': base64Encode(box.mac.bytes),
      },
      'payload': base64Encode(box.cipherText),
    };
    return const JsonEncoder.withIndent('  ').convert(body);
  }

  Future<Map<String, Object?>> importJson({
    required String raw,
    required String password,
  }) async {
    final Map<String, Object?> body;
    try {
      body = jsonDecode(raw) as Map<String, Object?>;
    } on FormatException {
      throw const BackupException('不是合法 JSON');
    }
    if (body['format'] != format) {
      throw const BackupException('不是本应用的备份文件');
    }
    if ((body['version'] as num?)?.toInt() != version) {
      throw BackupException('备份版本不支持：${body['version']}');
    }
    final kdf = body['kdf'] as Map<String, Object?>? ?? {};
    final cipher = body['cipher'] as Map<String, Object?>? ?? {};
    final salt = base64Decode(kdf['salt'] as String);
    final key = await _derive(password, salt);
    final box = SecretBox(
      base64Decode(body['payload'] as String),
      nonce: base64Decode(cipher['nonce'] as String),
      mac: Mac(base64Decode(cipher['mac'] as String)),
    );
    try {
      final clear = await _aes.decrypt(box, secretKey: key);
      return jsonDecode(utf8.decode(clear)) as Map<String, Object?>;
    } on SecretBoxAuthenticationError {
      throw const BackupException('口令不对，或文件已损坏');
    }
  }
}

class BackupException implements Exception {
  const BackupException(this.message);
  final String message;

  @override
  String toString() => '备份失败：$message';
}