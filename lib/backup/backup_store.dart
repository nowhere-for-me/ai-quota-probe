import '../core/models.dart';
import '../data/repository.dart';
import '../data/secrets.dart';
import 'backup.dart';

/// 把「账号 + 凭据 + 设置」打包成口令加密文本，并能导回来。
class BackupStore {
  BackupStore({
    required this.repo,
    required this.secrets,
    BackupService? backup,
  }) : _backup = backup ?? BackupService();

  final Repository repo;
  final SecretStore secrets;
  final BackupService _backup;

  /// 导出为 JSON 文本（已加密，不含明文）。
  Future<String> exportJson(String password) async {
    final accounts = await repo.accounts();
    final secretMap = <String, String>{};
    for (final a in accounts) {
      final v = await secrets.read(a.secretRef);
      if (v != null) secretMap[a.id] = v;
    }
    final settings = await repo.allSettings();
    return _backup.exportJson(
      password: password,
      payload: {
        'accounts': [for (final a in accounts) a.toMap()],
        'secrets': secretMap,
        'settings': settings,
      },
    );
  }

  /// 导入：按 id 合并，已存在则覆盖；返回导入的账号数。
  Future<int> importJson(String raw, String password) async {
    final payload = await _backup.importJson(raw: raw, password: password);

    final accountsRaw = payload['accounts'];
    if (accountsRaw is! List) {
      throw const BackupException('备份里没有账号');
    }
    final secretsRaw = payload['secrets'];
    final settingsRaw = payload['settings'];

    var count = 0;
    for (final item in accountsRaw) {
      if (item is! Map) continue;
      final map = item.map((k, v) => MapEntry(k.toString(), v));
      final account = Account.fromMap(map);
      await repo.saveAccount(account);
      if (secretsRaw is Map) {
        final v = secretsRaw[account.id];
        if (v is String && v.isNotEmpty) {
          await secrets.write(account.secretRef, v);
        }
      }
      count++;
    }

    if (settingsRaw is Map) {
      for (final e in settingsRaw.entries) {
        await repo.setSetting(e.key.toString(), e.value.toString());
      }
    }
    return count;
  }
}