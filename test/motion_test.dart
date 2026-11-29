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