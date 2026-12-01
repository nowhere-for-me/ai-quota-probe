import 'package:ai_quota/data/repo.dart';
import 'package:ai_quota/features/detail/usage_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

DateTime _day(DateTime today, int ago, [int hour = 0]) =>
    DateTime(today.year, today.month, today.day - ago, hour);

String _keyDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

Finder _cell(DateTime d) => find.byKey(ValueKey('usage-day-${_keyDate(d)}'));

SnapshotPoint _point(DateTime today, int ago, int hour, double value) =>
    SnapshotPoint(_day(today, ago, hour).millisecondsSinceEpoch, value);

Future<void> _open(WidgetTester tester, List<SnapshotPoint> history,
    {double width = 480, double scale = 1}) async {
  await tester.binding.setSurfaceSize(Size(width, 700));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: Scaffold(body: SingleChildScrollView(child: Padding(
        padding: const EdgeInsets.all(12),
        child: UsagePanel(history: history, unit: '点'),
      ))),
    );
  })));
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

// Exercise the same painter installed on screen without device fonts,
// platform-specific golden images or a dependency on a mocking package.
class _Trace extends Fake implements Canvas {
  final lines = <(Offset, Offset)>[];
  final points = <Offset>[];

  @override
  void drawRect(Rect rect, Paint paint) {}

  @override
  void drawLine(Offset p1, Offset p2, Paint paint) => lines.add((p1, p2));

  @override
  void drawCircle(Offset c, double radius, Paint paint) => points.add(c);
}

_Trace _trace(WidgetTester tester) {
  final widget = tester.widget<CustomPaint>(find.byKey(const ValueKey('usage-trend')));
  final trace = _Trace();
  widget.painter!.paint(trace, const Size(300, 100));
  return trace;
}

void main() {
  testWidgets('周一对齐；选择日期区分无数据、单样本、真实零和下降量', (tester) async {
    final today = DateTime.now();
    await _open(tester, [
      _point(today, 1, 8, 18), _point(today, 1, 9, 16),
      _point(today, 1, 10, 20), _point(today, 1, 11, 17),
      _point(today, 2, 8, 0), _point(today, 2, 9, 0),
      _point(today, 3, 8, 12),
    ]);
    const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
    for (var ago = 0; ago < 7; ago++) {
      final d = _day(today, ago);
      expect(tester.getCenter(_cell(d)).dx,
          closeTo(tester.getCenter(find.text(weekdays[d.weekday - 1])).dx, .1));
    }
    expect(find.text('日末剩余：未知'), findsOneWidget);
    expect(find.text('估算用量：未知'), findsOneWidget);
    await _tap(tester, _cell(_day(today, 3)));
    expect(find.text('样本数：1'), findsOneWidget);
    expect(find.text('日末剩余：12 点'), findsOneWidget);
    expect(find.text('估算用量：未知（仅 1 个样本）'), findsOneWidget);
    await _tap(tester, _cell(_day(today, 2)));
    expect(find.text('日末剩余：0 点'), findsOneWidget);
    expect(find.text('估算用量：0 点'), findsOneWidget);
    await _tap(tester, _cell(_day(today, 1)));
    expect(find.text('日末剩余：17 点'), findsOneWidget);
    expect(find.text('估算用量：5 点'), findsOneWidget);
    expect(find.textContaining('不是官方账单'), findsOneWidget);
  });

  testWidgets('趋势按日等距，未知断线；切换到用量后单样本不连线', (tester) async {
    final today = DateTime.now();
    await _open(tester, [
      _point(today, 4, 8, 9), _point(today, 4, 9, 6),
      _point(today, 3, 8, 7),
      _point(today, 1, 8, 1), _point(today, 1, 9, 1),
    ]);
    await _tap(tester, find.text('7 天'));
    final closing = _trace(tester);
    expect(closing.points, hasLength(3));
    expect(closing.lines, [(closing.points[0], closing.points[1])]);
    expect(closing.points[2].dx - closing.points[1].dx,
        closeTo(2 * (closing.points[1].dx - closing.points[0].dx), .001));
    await _tap(tester, find.text('估算用量'));
    final use = _trace(tester);
    expect(use.points.map((p) => p.dx).toList(),
        [closing.points[0].dx, closing.points[2].dx]);
    expect(use.lines, isEmpty);

    final chart = find.byKey(const ValueKey('usage-trend'));
    await tester.ensureVisible(chart);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(chart)); // Middle of 7 days: 3 days ago.
    await tester.pumpAndSettle();
    expect(find.text('${_keyDate(_day(today, 3))} · 当日明细'), findsOneWidget);
    expect(find.text('估算用量：未知（仅 1 个样本）'), findsOneWidget);
  });

  testWidgets('窄屏放大字体可选择完整日历，缩短时段不保留区间外选择', (tester) async {
    final today = DateTime.now();
    await _open(tester, const [], width: 280, scale: 2);
    expect(tester.takeException(), isNull);
    await _tap(tester, _cell(_day(today, 29)));
    expect(find.text('${_keyDate(_day(today, 29))} · 当日明细'), findsOneWidget);
    await _tap(tester, find.text('7 天'));
    expect(_cell(_day(today, 7)), findsNothing);
    expect(_cell(_day(today, 6)), findsOneWidget);
    expect(find.text('${_keyDate(today)} · 当日明细'), findsOneWidget);
    await _tap(tester, find.text('30 天'));
    expect(_cell(_day(today, 29)), findsOneWidget);
    expect(find.text('所选时段暂无剩余额度数据'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
