import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../data/repository.dart';
import '../../state/app_state.dart';
import '../../widgets/motion.dart';
import 'usage_panel.dart';

class DetailPage extends StatefulWidget {
  const DetailPage({super.key, required this.state, required this.accountId});

  final AppState state;
  final String accountId;

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  Account? _account;
  List<QuotaWindow> _windows = const [];
  Map<String, List<SnapshotPoint>> _history = const {};
  bool _loading = true;
  bool _refreshing = false;
  String? _selectedWindowId;

  // Never present model counts or Kimi's balance breakdown as consumption.
  List<QuotaWindow> get _series => _windows.where((w) =>
      w.metric != 'models' && w.metric != 'balance_split' &&
      (w.remaining != null || (_history[w.id]?.isNotEmpty ?? false))).toList();

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await widget.state.refreshAccount(widget.accountId);
      if (mounted) await _load();
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final acc = widget.state.accounts.where((a) => a.id == widget.accountId);
    final windows = widget.state.windowsByAccount[widget.accountId] ?? const [];
    final hist = <String, List<SnapshotPoint>>{};
    for (final w in windows) {
      hist[w.id] = await widget.state.repo.history(w.id);
    }
    if (!mounted) return;
    setState(() {
      _account = acc.isEmpty ? null : acc.first;
      _windows = windows;
      _history = hist;
      _loading = false;
    });
  }

  QuotaWindow? get _primary {
    if (_windows.isEmpty) return null;
    return _windows.firstWhere(
      (w) => w.kind == WindowKind.money,
      orElse: () => _windows.first,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final acc = _account;
    final series = _series;
    final active = series.isEmpty ? null : series.firstWhere((w) => w.id == _selectedWindowId, orElse: () => series.first);
    return Scaffold(
      appBar: AppBar(
        title: Text(acc == null ? '详情' : '${acc.label} · ${acc.platform}'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _loading || _refreshing ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                if (_primary != null)
                  _HeroAmount(
                    accountId: widget.accountId,
                    window: _primary!,
                  ),
                _header(context, acc),
                const SizedBox(height: 12),
                if (_windows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                        child: Text('还没有数据，点右上角刷新',
                            style: t.textTheme.bodySmall)),
                  ),
                if (active != null) ...[
                  if (series.length > 1)
                    Wrap(spacing: 8, runSpacing: 4, children: [
                      for (final w in series)
                        ChoiceChip(label: Text('${_WindowBlock._metricName(w.metric)} · ${w.unit}'),
                            selected: w.id == active.id,
                            onSelected: (_) => setState(() => _selectedWindowId = w.id)),
                    ]),
                  UsagePanel(key: ValueKey(active.id), history: _history[active.id] ?? const [], unit: active.unit),
                  const SizedBox(height: 16),
                ] else if (_windows.isNotEmpty)
                  const Padding(padding: EdgeInsets.only(bottom: 12), child: Text('平台未提供剩余量，无法估算用量趋势。')),
                if (_windows.isNotEmpty) _SectionTitle('额度明细'),
                for (final w in _windows) ...[
                  _WindowBlock(window: w),
                  const SizedBox(height: 8),
                ],
              ],
            ),
    );
  }

  Widget _header(BuildContext context, Account? acc) {
    final t = Theme.of(context);
    final last = acc?.lastOkAt;
    final lastText = last == null
        ? '从未成功'
        : '上次成功 ${_ago(DateTime.fromMillisecondsSinceEpoch(last))}';
    return Row(
      children: [
        Icon(_statusIcon(acc?.status),
            size: 18,
            color: acc?.status == 'ok' ? Colors.green : t.colorScheme.outline),
        const SizedBox(width: 6),
        Expanded(child: Text(lastText, style: t.textTheme.bodySmall)),
        const SizedBox(width: 6),
        Text(_statusText(acc?.status), style: t.textTheme.labelSmall),
      ],
    );
  }

  static String _statusText(String? s) => switch (s) {
        'ok' => '正常',
        'expired' => '需重新登录',
        'blocked' => '被拦截',
        'limited' => '被限流',
        _ => '未知',
      };

  static IconData _statusIcon(String? s) =>
      s == 'ok' ? Icons.check_circle_outline : Icons.error_outline;
}

class _WindowBlock extends StatelessWidget {
  const _WindowBlock({required this.window});

  final QuotaWindow window;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(_metricName(window.metric),
                      style: t.textTheme.titleSmall),
                ),
                Text(_windowName(window.window), style: t.textTheme.labelSmall),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              window.remaining == null
                  ? '—'
                  : '${window.remaining!.toStringAsFixed(2)} ${window.unit}',
              style: t.textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            if (window.remainingRatio != null) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: window.remainingRatio,
                  minHeight: 6,
                  backgroundColor: t.colorScheme.surfaceContainerHighest,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '已用 ${window.used?.toStringAsFixed(2) ?? '?'} / ${window.limitValue?.toStringAsFixed(2) ?? '?'}',
                style: t.textTheme.labelSmall,
              ),
            ],
            if (window.resetAt != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '重置：${_date(DateTime.fromMillisecondsSinceEpoch(window.resetAt!))}',
                  style: t.textTheme.labelSmall,
                ),
              ),

          ],
        ),
      ),
    );
  }

  static String _metricName(String m) => switch (m) {
        'balance' => '余额',
        'credits' => '可用额度',
        'models' => '可见模型',
        'key_usage' => 'Key 用量',
        'balance_split' => '现金 + 代金券',
        'weekly' => '每周额度',
        _ => m,
      };

  static String _windowName(String w) => switch (w) {
        'balance' => '账户余额',
        'weekly' => '每周',
        '5h' => '5 小时',
        'monthly' => '每月',
        'cycle' => '账单周期',
        _ => w,
      };
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(text, style: Theme.of(context).textTheme.titleSmall),
      );
}

String _ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return '刚刚';
  if (d.inMinutes < 60) return '${d.inMinutes} 分钟前';
  if (d.inHours < 24) return '${d.inHours} 小时前';
  return '${d.inDays} 天前';
}

String _date(DateTime t) =>
    '${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')} '
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

class _HeroAmount extends StatelessWidget {
  const _HeroAmount({required this.accountId, required this.window});

  final String accountId;
  final QuotaWindow window;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Hero(
      tag: 'amount_$accountId',
      child: AnimatedMoney(
        value: window.remaining,
        unit: window.unit,
        style: t.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }
}
