import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/widgets/motion.dart';

Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('AnimatedMoney 走完动画后显示两位小数与币种前缀', (tester) async {
    await tester.pumpWidget(host(const AnimatedMoney(value: 12.5, unit: 'CNY')));
    await tester.pumpAndSettle();
    expect(find.text('¥12.50'), findsOneWidget);
  });

  testWidgets('首次出现直接显示终值，不闪 0', (tester) async {
    await tester.pumpWidget(host(const AnimatedMoney(value: 1.72, unit: 'CNY')));
    await tester.pump(); // 只推进一帧，动画还没跑
    expect(find.text('¥1.72'), findsOneWidget);
    expect(find.text('¥0.00'), findsNothing);
  });

  testWidgets('数值变化时才滚动过渡', (tester) async {
    await tester.pumpWidget(host(const AnimatedMoney(value: 1.72, unit: 'CNY')));
    await tester.pumpAndSettle();
    await tester.pumpWidget(host(const AnimatedMoney(value: 9.99, unit: 'CNY')));
    await tester.pump(const Duration(milliseconds: 50)); // 过渡中
    expect(find.text('¥9.99'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('¥9.99'), findsOneWidget);
  });

  testWidgets('AnimatedMoney 无值时显示占位符而不是 0', (tester) async {
    await tester.pumpWidget(host(const AnimatedMoney(value: null, unit: 'USD')));
    await tester.pumpAndSettle();
    expect(find.text('—'), findsOneWidget);
    expect(find.textContaining('0.00'), findsNothing);
  });

  testWidgets('美元用 \$ 前缀', (tester) async {
    await tester.pumpWidget(host(const AnimatedMoney(value: 3, unit: 'USD')));
    await tester.pumpAndSettle();
    expect(find.text(r'$3.00'), findsOneWidget);
  });

  testWidgets('StaggeredIn 最终完全可见', (tester) async {
    await tester.pumpWidget(host(const StaggeredIn(index: 3, child: Text('卡片'))));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    final opacity = tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity));
    expect(opacity.opacity, 1);
    expect(find.text('卡片'), findsOneWidget);
  });

  testWidgets('系统开启减少动效时，时长归零', (tester) async {
    late Duration d;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Builder(builder: (c) {
          d = motionDuration(c, 300);
          return const SizedBox();
        }),
      ),
    );
    expect(d, Duration.zero);
  });

  testWidgets('骨架屏在减少动效时静态显示', (tester) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: host(const SkeletonBox()),
      ),
    );
    await tester.pump();
    expect(find.byType(SkeletonBox), findsOneWidget);
  });
}