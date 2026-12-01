import 'package:ai_quota/data/memory_repo.dart';
import 'package:ai_quota/data/secrets.dart';
import 'package:ai_quota/features/add/add_account_sheet.dart';
import 'package:ai_quota/providers/quota_provider.dart';
import 'package:ai_quota/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('format hint makes no selection; switching provider clears its secret', (tester) async {
    final state = AppState(repo: MemoryRepo(), secrets: MemorySecretStore(), registry: ProviderRegistry());
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AddAccountSheet(state: state))));
    final secret = find.byWidgetPredicate((w) => w is TextField && w.obscureText);
    final hint = find.text('本机识别 Key 格式（不联网）');
    expect(hint, findsNothing);
    await tester.enterText(secret, 'sk-or-v1-demo');
    await tester.pump();
    expect(hint, findsOneWidget);
    await tester.tap(hint);
    await tester.pump();
    expect(find.textContaining('未联网验证'), findsOneWidget);

    final menu = find.byType(DropdownButton<String>);
    final button = tester.widget<DropdownButton<String>>(menu);
    expect(button.value, isNull);
    expect(button.items!.where((item) => item.value == 'workbuddy'), hasLength(1));
    button.onChanged!('deepseek');
    await tester.pump();
    expect(hint, findsNothing);
    expect(tester.widget<TextField>(secret).controller!.text, 'sk-or-v1-demo');
    tester.widget<DropdownButton<String>>(menu).onChanged!('workbuddy');
    await tester.pump();
    expect(tester.widget<TextField>(secret).controller!.text, isEmpty);
    expect(find.text('扫码登录 WorkBuddy'), findsOneWidget);
  });
}
