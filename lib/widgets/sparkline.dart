import 'package:flutter/material.dart';

/// 把任意数值序列归一化到 0..1，供折线图使用。
///
/// - 空列表 → 空
/// - 单点 / 全相等 → 全部 0.5（画在中间，不假装有波动）
List<double> normalizePoints(List<double> values) {
  if (values.isEmpty) return const [];
  if (values.length == 1) return const [0.5];
  var min = values.first;
  var max = values.first;
  for (final v in values) {
    if (v < min) min = v;
    if (v > max) max = v;
  }
  final span = max - min;
  if (span == 0) return List<double>.filled(values.length, 0.5);
  return [for (final v in values) (v - min) / span];
}

/// 轻量折线图：无坐标轴、无交互，只表达趋势。
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.values,
    this.color,
    this.height = 96,
    this.showEndpoints = true,
  });

  final List<double> values;
  final Color? color;
  final double height;
  final bool showEndpoints;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = color ?? t.colorScheme.primary;
    if (values.length < 2) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            values.isEmpty ? '还没有历史数据' : '只有 1 个数据点',
            style: t.textTheme.labelSmall,
          ),
        ),
      );
    }
    final lo = values.reduce((a, b) => a < b ? a : b);
    final hi = values.reduce((a, b) => a > b ? a : b);
    return SizedBox(
      height: height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: CustomPaint(
              painter: _SparkPainter(
                points: normalizePoints(values),
                color: c,
                fill: c.withValues(alpha: 0.12),
              ),
            ),
          ),
          if (showEndpoints) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(lo.toStringAsFixed(2), style: t.textTheme.labelSmall),
                Text(hi.toStringAsFixed(2), style: t.textTheme.labelSmall),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter({required this.points, required this.color, required this.fill});

  final List<double> points;
  final Color color;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final dx = size.width / (points.length - 1);
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      // 0 → 底部，1 → 顶部，留 2px 边距避免被裁
      final x = i * dx;
      final y = size.height - 2 - points[i] * (size.height - 4);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    final area = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(area, Paint()..color = fill);

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SparkPainter old) =>
      old.points != points || old.color != color;
}