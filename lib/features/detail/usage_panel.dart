import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/usage_series.dart';
import '../../data/repo.dart';

/// Daily observations of one quota window, in the device's local calendar.
class UsagePanel extends StatefulWidget {
  const UsagePanel({required this.history, required this.unit, super.key});

  final List<SnapshotPoint> history;
  final String unit;

  @override
  State<UsagePanel> createState() => _UsagePanelState();
}

class _UsagePanelState extends State<UsagePanel> {
  int _range = 30;
  bool _showUse = false;
  DateTime? _selected;

  @override
  Widget build(BuildContext context) {
    final all = buildUsageDays(widget.history, now: DateTime.now(), days: 30);
    final days = all.sublist(all.length - _range);
    final selected = days.firstWhere((d) => d.date == _selected,
        orElse: () => days.last);
    final theme = Theme.of(context);
    final title = theme.textTheme.titleSmall;
    final detail = selected.samples == 1
        ? '未知（仅 1 个样本）'
        : _amount(_use(selected), widget.unit);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('用量日历', style: theme.textTheme.titleMedium),
        Text('${_shortDate(days.first.date)} – ${_shortDate(days.last.date)}  ·  ${days.where((d) => d.samples > 0).length} 天有记录',
            style: theme.textTheme.bodySmall),
        Wrap(spacing: 8, children: [
          for (final range in [7, 30])
            ChoiceChip(
              label: Text('$range 天'),
              selected: _range == range,
              onSelected: (_) => setState(() {
                _range = range;
                if (!all.skip(all.length - range).any((d) => d.date == _selected)) {
                  _selected = null;
                }
              }),
            ),
        ]),
        _Calendar(
          days: days,
          selected: selected.date,
          unit: widget.unit,
          onSelect: (d) => setState(() => _selected = d.date),
        ),
        const SizedBox(height: 4),
        Text('颜色表示估算用量的高低。0：无下降；·：仅 1 个样本；—：未知。点选日期或趋势查看明细。',
            style: theme.textTheme.bodySmall),
        const Divider(height: 28),
        Text('每日趋势', style: theme.textTheme.titleMedium),
        Wrap(spacing: 8, children: [
          for (final use in [false, true])
            ChoiceChip(
              label: Text(use ? '估算用量' : '日末剩余'),
              selected: _showUse == use,
              onSelected: (_) => setState(() => _showUse = use),
            ),
        ]),
        _Trend(
          days: days,
          showUse: _showUse,
          unit: widget.unit,
          selected: days.indexOf(selected),
          onSelect: (d) => setState(() => _selected = d.date),
        ),
        const SizedBox(height: 12),
        Semantics(
          container: true,
          liveRegion: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${_date(selected.date)} · 当日明细', style: title),
            Text('样本数：${selected.samples}'),
            Text('日末剩余：${_amount(selected.closing, widget.unit)}'),
            Text('估算用量：$detail'),
          ]),
        ),
        const SizedBox(height: 8),
        Text('估算用量不是官方账单：仅累计同一天相邻样本的剩余额度下降量，回升不抵扣，不跨日计算。',
            style: theme.textTheme.bodySmall),
      ],
    );
  }
}

// A sum of finite drops can overflow. Treat it as unknown, never as heat.
double? _use(UsageDay day) {
  final n = day.estimatedUse;
  return n != null && n.isFinite ? n : null;
}

String _shortDate(DateTime d) => '${d.month}/${d.day}';
String _date(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _amount(double? n, String unit) {
  if (n == null) return '未知';
  final parts = n.toStringAsPrecision(6).split('e');
  final mantissa = parts.first.contains('.')
      ? parts.first.replaceFirst(RegExp(r'\.?0+$'), '')
      : parts.first;
  final number = n == 0 ? '0' : [mantissa, ...parts.skip(1)].join('e');
  return unit.isEmpty ? number : '$number $unit';
}

class _Calendar extends StatelessWidget {
  const _Calendar({required this.days, required this.selected, required this.unit,
    required this.onSelect});

  final List<UsageDay> days;
  final DateTime selected;
  final String unit;
  final ValueChanged<UsageDay> onSelect;

  @override
  Widget build(BuildContext context) {
    const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
    final leading = days.first.date.weekday - DateTime.monday;
    final weeks = (leading + days.length + 6) ~/ 7;
    final peak = days.fold<double>(0, (v, d) => math.max(v, _use(d) ?? 0.0));
    final scheme = Theme.of(context).colorScheme;
    final cellWidth = math.max(48.0, MediaQuery.textScalerOf(context).scale(14) * 2.4 + 4);
    return LayoutBuilder(builder: (context, bounds) {
      // Keep weekdays aligned and dates legible even at large accessibility
      // scales. Only the calendar scrolls sideways if seven cells cannot fit.
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: math.max(bounds.maxWidth, 7 * cellWidth),
          child: Table(children: [
            TableRow(children: [
              for (final name in weekdays)
                Semantics(label: '周$name', excludeSemantics: true,
                    child: Center(child: Text(name))),
            ]),
            for (var w = 0; w < weeks; w++)
              TableRow(children: [
                for (var c = 0; c < 7; c++)
                  if (w * 7 + c - leading < 0 || w * 7 + c - leading >= days.length)
                    const SizedBox.shrink()
                  else
                    _cell(days[w * 7 + c - leading], peak, scheme),
              ]),
          ]),
        ),
      );
    });
  }

  Widget _cell(UsageDay day, double peak, ColorScheme scheme) {
    final use = _use(day);
    final heat = use == null || peak == 0 ? 0.0 : use / peak;
    final hasUse = use != null && use > 0;
    final fill = hasUse
        ? Color.lerp(scheme.primaryContainer, scheme.primary, heat)!
        : day.samples == 0 ? scheme.surface : scheme.surfaceContainerHighest;
    final ink = hasUse && heat > .55 ? scheme.onPrimary : scheme.onSurface;
    final isSelected = day.date == selected;
    final description = day.samples == 1 ? '仅 1 个样本' : '估算用量${_amount(use, unit)}';
    final radius = BorderRadius.circular(6);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Semantics(
        key: ValueKey('usage-day-${_date(day.date)}'),
        label: '${_date(day.date)}，$description，日末剩余${_amount(day.closing, unit)}',
        button: true,
        selected: isSelected,
        excludeSemantics: true,
        onTap: () => onSelect(day),
        child: Material(
          color: fill,
          shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(
            width: isSelected ? 2 : 1,
            color: isSelected ? scheme.onSurface : scheme.outlineVariant,
          )),
          child: InkWell(
            borderRadius: radius,
            onTap: () => onSelect(day),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('${day.date.day}', style: TextStyle(fontSize: 14, color: ink)),
                Text(hasUse ? '●' : use == 0 ? '0' : day.samples == 1 ? '·' : '—',
                    style: TextStyle(fontSize: 11, color: ink)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Trend extends StatelessWidget {
  const _Trend({required this.days, required this.showUse, required this.unit,
    required this.selected, required this.onSelect});

  final List<UsageDay> days;
  final bool showUse;
  final String unit;
  final int selected;
  final ValueChanged<UsageDay> onSelect;

  @override
  Widget build(BuildContext context) {
    final values = [for (final day in days) showUse ? _use(day) : day.closing];
    final known = values.whereType<double>();
    final low = known.isEmpty ? 0.0 : known.reduce(math.min);
    final high = known.isEmpty ? 0.0 : known.reduce(math.max);
    final t = Theme.of(context);
    final label = t.textTheme.labelSmall;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(known.isEmpty ? '所选时段暂无${showUse ? '可估算用量' : '剩余额度数据'}'
          : '范围：${_amount(low, unit)} 至 ${_amount(high, unit)}', style: label),
      LayoutBuilder(builder: (context, box) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true, // Each day is accessible in the calendar.
        onTapUp: (tap) {
          final plotWidth = math.max(1.0, box.maxWidth - 2 * _TrendPainter.pad);
          final i = ((tap.localPosition.dx - _TrendPainter.pad) / plotWidth *
              (days.length - 1)).round().clamp(0, days.length - 1).toInt();
          onSelect(days[i]);
        },
        child: CustomPaint(
          key: const ValueKey('usage-trend'),
          size: Size(box.maxWidth, 100),
          painter: _TrendPainter(values, low, high, selected, t.colorScheme),
        ),
      )),
      Row(children: [
        Expanded(child: Text(_shortDate(days.first.date), style: label)),
        Expanded(child: Text(_shortDate(days.last.date), style: label, textAlign: TextAlign.end)),
      ]),
    ]);
  }
}

class _TrendPainter extends CustomPainter {
  const _TrendPainter(this.values, this.low, this.high, this.selected, this.scheme);
  static const pad = 5.0;

  final List<double?> values;
  final double low, high;
  final int selected;
  final ColorScheme scheme;

  @override
  void paint(Canvas canvas, Size size) {
    final dx = (size.width - 2 * pad) / (values.length - 1);
    final paint = Paint()..color = scheme.outlineVariant;
    canvas.drawRect(Rect.fromLTWH(pad + dx * selected - 1, pad, 2, size.height - 2 * pad), paint);
    paint..color = scheme.primary..strokeWidth = 2;
    Offset? previous;
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      if (v == null) {
        previous = null; // No segment may cross a missing calendar date.
        continue;
      }
      final span = high - low;
      final fraction = high == low ? .5 : span.isFinite ? (v - low) / span
          : (v / 2 - low / 2) / (high / 2 - low / 2);
      final point = Offset(pad + i * dx, pad + (1 - fraction) * (size.height - 2 * pad));
      if (previous != null) canvas.drawLine(previous, point, paint);
      canvas.drawCircle(point, i == selected ? 4 : 2.5, paint);
      previous = point;
    }
  }

  @override
  bool shouldRepaint(_TrendPainter oldDelegate) => oldDelegate.values != values ||
      oldDelegate.selected != selected || oldDelegate.scheme != scheme;
}
