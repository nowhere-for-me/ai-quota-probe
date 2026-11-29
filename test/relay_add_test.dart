import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/core/models.dart';
import 'package:ai_quota/data/memory_repo.dart';
import 'package:ai_quota/data/secrets.dart';
import 'package:ai_quota/providers/deepseek.dart';
import 'package:ai_quota/providers/quota_provider.dart';
import 'package:ai_quota/providers/relay.dart';
import 'package:ai_quota/state/app_state.dart';

void main() {
  late MemoryRepo repo;
  late AppState state;

  setUp(() {
    repo = MemoryRepo();
    state = AppState(
      repo: repo,
      secrets: MemorySecretStore(),
      registry: ProviderRegistry([DeepSeekProvider(), RelayProvider()]),
    );
  });

  test('中转站不填 baseUrl 直接拒绝', () async {
    await expectLater(
      state.addAccount(platform: 'relay', label: '我的站', secret: 'sk-x'),
      throwsA(isA<FormatException>()),
    );
    expect(await repo.accounts(), isEmpty);
  });

  test('baseUrl 必须是 http(s)', () async {
    await expectLater(
      state.addAccount(
          platform: 'relay', label: '站点', secret: 'sk-x', baseUrl: 'ftp://a.b'),
      throwsA(isA<FormatException>()),
    );
  });

  test('带 baseUrl 与换算系数能存下来', () async {
    await state.addAccount(
      platform: 'relay',
      label: '我的站',
      secret: 'sk-x',
      baseUrl: 'https://api.example.com/',
      quotaPerUnit: 100000,
    );
    final acc = (await repo.accounts()).single;
    expect(acc.authKind, AuthKind.relay);
    expect(acc.baseUrl, 'https://api.example.com'); // 已去尾部斜杠? 保留原样
    expect(acc.quotaPerUnit, 100000);
    expect(await state.secrets.read(acc.secretRef), 'sk-x');
  });

  test('普通平台不要求 baseUrl', () async {
    await state.addAccount(platform: 'deepseek', label: '主号', secret: 'sk-x');
    final acc = (await repo.accounts()).single;
    expect(acc.baseUrl, isNull);
    expect(acc.quotaPerUnit, isNull);
  });
}