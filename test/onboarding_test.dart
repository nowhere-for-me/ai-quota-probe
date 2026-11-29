import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:ai_quota/app.dart';
import 'package:ai_quota/data/db.dart';
import 'package:ai_quota/data/repository.dart';
import 'package:ai_quota/data/secrets.dart';
import 'package:ai_quota/providers/quota_provider.dart';
import 'package:ai_quota/state/app_state.dart';

void main() {
  sqfliteFfiInit();
  late AppState state;

  setUp(() async {
    final db = await openAppDb(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    state = AppState(
      repo: Repository(db),
      secrets: MemorySecretStore(),
      registry: ProviderRegistry(),
    );
    await state.load();
  });

  testWidgets('首次进入显示引导，且隐私未勾选时不能下一步', (tester) async {
    await tester.pumpWidget(AiQuotaApp(state: state));
    await tester.pumpAndSettle();

    expect(find.textContaining('收进一处'), findsOneWidget);
    expect(find.text('跳过'), findsOneWidget);

    // 第一屏可前进
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();
    expect(find.text('先说清楚数据在哪'), findsOneWidget);

    // 没勾隐私 → 下一步禁用
    final btn = tester.widget<FilledButton>(find.widgetWithText(FilledButton, '下一步'));
    expect(btn.onPressed, isNull);

    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    final btn2 = tester.widget<FilledButton>(find.widgetWithText(FilledButton, '下一步'));
    expect(btn2.onPressed, isNotNull);
  });

  testWidgets('选平台后才能进入添加账号页', (tester) async {
    await tester.pumpWidget(AiQuotaApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(find.text('下一步')); // 欢迎 → 隐私
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('下一步')); // 隐私 → 选平台
    await tester.pumpAndSettle();

    expect(find.text('你要看哪些平台？'), findsOneWidget);
    final btn = tester.widget<FilledButton>(find.widgetWithText(FilledButton, '下一步'));
    expect(btn.onPressed, isNull, reason: '一个都没选就不能继续');

    await tester.tap(find.widgetWithText(FilterChip, 'DeepSeek'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();

    expect(find.text('添加第一个账号'), findsOneWidget);
    expect(find.text('保存并开始'), findsOneWidget);
  });

  testWidgets('跳过会写入标记并进入总览', (tester) async {
    await tester.pumpWidget(AiQuotaApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(find.text('跳过'));
    await tester.pumpAndSettle();

    expect(find.text('还没有添加平台'), findsOneWidget);
    expect(state.onboarded, isTrue);
    // 标记落库：重建状态也应直接进总览
    await state.load();
    expect(state.onboarded, isTrue);
  });
}