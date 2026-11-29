import 'package:flutter_test/flutter_test.dart';
import 'package:ai_quota/app.dart';

void main() {
  testWidgets('App 启动后落在总览页，三个页签都在', (tester) async {
    await tester.pumpWidget(const AiQuotaApp());
    await tester.pumpAndSettle();

    expect(find.text('总览'), findsWidgets);
    expect(find.text('还没有添加平台'), findsOneWidget);
    expect(find.text('签到'), findsWidgets);
    expect(find.text('设置'), findsWidgets);
  });

  testWidgets('切到签到页与设置页', (tester) async {
    await tester.pumpWidget(const AiQuotaApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('签到').last);
    await tester.pumpAndSettle();
    expect(find.text('还没有可签到的平台'), findsOneWidget);

    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle();
    expect(find.text('汇率'), findsOneWidget);
    expect(find.text('导出备份'), findsOneWidget);
  });

  testWidgets('总览点添加平台会弹提示', (tester) async {
    await tester.pumpWidget(const AiQuotaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加平台'));
    await tester.pumpAndSettle();
    expect(find.textContaining('S5 实现'), findsOneWidget);
  });
}