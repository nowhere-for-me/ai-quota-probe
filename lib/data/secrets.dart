import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 凭据存取接口。数据库里只存 `secretRef`，真正的 Key/Cookie 在这里。
abstract class SecretStore {
  Future<String?> read(String ref);
  Future<void> write(String ref, String value);
  Future<void> delete(String ref);
}

/// Android Keystore 实现（生产用）。
class KeystoreSecretStore implements SecretStore {
  KeystoreSecretStore([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String ref) => _storage.read(key: ref);

  @override
  Future<void> write(String ref, String value) =>
      _storage.write(key: ref, value: value);

  @override
  Future<void> delete(String ref) => _storage.delete(key: ref);
}

/// 内存实现，仅测试用。
class MemorySecretStore implements SecretStore {
  final Map<String, String> _m = {};

  @override
  Future<String?> read(String ref) async => _m[ref];

  @override
  Future<void> write(String ref, String value) async => _m[ref] = value;

  @override
  Future<void> delete(String ref) async => _m.remove(ref);
}