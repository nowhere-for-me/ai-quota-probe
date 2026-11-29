import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:ai_quota/backup/backup.dart';
import 'package:ai_quota/backup/backup_store.dart';
import 'package:ai_quota/core/models.dart';
import 'package:ai_quota/data/db.dart';
import 'package:ai_quota/data/repository.dart';
import 'package:ai_quota/data/secrets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Repository repo;
  late MemorySecretStore secrets;
  late BackupStore store;

  setUp(() async {
    final db = await openAppDb(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    repo = Repository(db);
    secrets = MemorySecretStore();
    store = BackupStore(repo: repo, secrets: secrets);
  });

  Future<void> seed() async {
    await repo.saveAccount(const Account(
      id: 'a1',
      platform: 'deepseek',
      label: '主号',
      authKind: AuthKind.apiKey,
      secretRef: 'secret_a1',
    ));
    await secrets.write('secret_a1', 'sk-abcdef');
    await repo.setSetting('fx.usd', '7.25');
  }

  test('导出 → 清空 → 导入，账号与凭据都回来', () async {
    await seed();
    final raw = await store.exportJson('pw');
    expect(raw.contains('sk-abcdef'), isFalse, reason: '明文不能出现在备份里');

    // 模拟换机：清空
    await repo.deleteAccount('a1');
    await secrets.delete('secret_a1');
    expect(await repo.accounts(), isEmpty);

    final n = await store.importJson(raw, 'pw');
    expect(n, 1);
    final accounts = await repo.accounts();
    expect(accounts.single.platform, 'deepseek');
    expect(await secrets.read('secret_a1'), 'sk-abcdef');
    expect(await repo.setting('fx.usd'), '7.25');
  });

  test('口令错误不能导入任何账号', () async {
    await seed();
    final raw = await store.exportJson('right');
    await repo.deleteAccount('a1');
    await expectLater(
      store.importJson(raw, 'wrong'),
      throwsA(isA<BackupException>()),
    );
    expect(await repo.accounts(), isEmpty);
  });

  test('重复导入是幂等的（按 id 覆盖）', () async {
    await seed();
    final raw = await store.exportJson('pw');
    expect(await store.importJson(raw, 'pw'), 1);
    expect(await store.importJson(raw, 'pw'), 1);
    expect(await repo.accounts(), hasLength(1));
  });

  test('剪贴板往返（导出文本可直接贴回）', () async {
    await seed();
    final raw = await store.exportJson('pw');
    await Clipboard.setData(ClipboardData(text: raw));
    final back = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    expect(back, isNotNull);
    expect((await store.importJson(back!, 'pw')), 1);
  });
}