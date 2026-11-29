import 'package:flutter_test/flutter_test.dart';
import 'package:ai_quota/main.dart';

void main() {
  testWidgets('探针 App 能启动并切换两个页签', (tester) async {
    await tester.pumpWidget(const ProbeApp());
    await tester.pumpAndSettle();

    // 底部两个页签
    expect(find.text('登录探针'), findsWidgets);
    expect(find.text('接口探针'), findsWidgets);

    // 切到接口页，确认能渲染出「发送」按钮
    await tester.tap(find.text('接口探针').last);
    await tester.pumpAndSettle();
    expect(find.text('发送'), findsOneWidget);
    expect(find.textContaining('Authorization'), findsWidgets);
  });
}