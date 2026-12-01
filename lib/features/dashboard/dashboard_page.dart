import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/valuation.dart';
import '../../providers/registry.dart';
import '../../state/app_state.dart';
import '../../widgets/motion.dart';
import '../detail/detail_page.dart';
import '../logs/log_panel_page.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key, required this.state, this.onAdd});

  final AppState state;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final accounts = state.accounts;
        return Scaffold(
          appBar: AppBar(
            title: const Text('总览'),
            actions: [
              if (accounts.isNotEmpty)
                IconButton(
                  tooltip: '刷新',
                  onPressed: state.loading ? null : state.refreshAll,
                  icon: state.loading
                      ? const SizedBox(
                          width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.refresh),
                ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: onAdd,
            icon: const Icon(Icons.add),
            label: const Text('添加平台'),
          ),
          body: accounts.isEmpty
              ? (state.loading ? _skeleton() : _empty(context))
              : _list(context),
        );
      },
    );
  }

  Widget _empty(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.account_balance_wallet_outlined,
                size: 56, color: t.colorScheme.outline),
            const SizedBox(height: 16),
            Text('还没有添加平台', style: t.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('添加后，这里会显示各家的余额、积分与配额。',
                textAlign: TextAlign.center, style: t.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }

  Widget _skeleton() => ListView(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 88),
        children: const [
          SkeletonBox(height: 96, radius: 16),
          SizedBox(height: 12),
          SkeletonBox(),
          SizedBox(height: 8),
          SkeletonBox(),
          SizedBox(height: 8),
          SkeletonBox(),
        ],
      );

  Widget _list(BuildContext context) {
    return RefreshIndicator(
      onRefresh: state.refreshAll,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
        children: [
          _Summary(state: state),
          const SizedBox(height: 12),
          if (state.lastError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => LogPanelPage(state: state),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline,
                        size: 14, color: Theme.of(context).colorScheme.error),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        state.lastError!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                            fontSize: 12),
                      ),
                    ),
                    const Icon(Icons.chevron_right, size: 14),
                  ],
                ),
              ),
            ),
          for (var i = 0; i < state.accounts.length; i++)
            StaggeredIn(
              key: ValueKey(state.accounts[i].id),
              index: i,
              child: RepaintBoundary(
                child: _AccountCard(state: state, account: state.accounts[i]),
              ),
            ),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final money = state.totalCny;
    final estimated = state.estimatedCny;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('余额合计', style: t.textTheme.labelMedium),
                const SizedBox(height: 4),
                AnimatedMoney(
                  value: money,
                  unit: 'CNY',
                  style: t.textTheme.headlineMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  estimated > 0
                      ? '含积分估值 ≈¥${estimated.toStringAsFixed(2)} · 美元按 ${state.usdRate}'
                      : '美元按 ${state.usdRate} 折算',
                  style: t.textTheme.labelSmall,
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${state.accounts.length} 个账号',
                  style: t.textTheme.labelMedium),
              const SizedBox(height: 4),
              Text(_updatedText(state), style: t.textTheme.labelSmall),
              if (state.loading) ...[
                const SizedBox(height: 4),
                Text('刷新中…',
                    style: t.textTheme.labelSmall
                        ?.copyWith(color: t.colorScheme.primary)),
              ] else if (state.lastErrorByAccount.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text('${state.lastErrorByAccount.length} 家刷新失败',
                    style: t.textTheme.labelSmall
                        ?.copyWith(color: t.colorScheme.error)),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.state, required this.account});
  final AppState state;
  final Account account;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final ws = state.windowsByAccount[account.id] ?? const <QuotaWindow>[];
    final primary = ws.isEmpty
        ? null
        : ws.firstWhere((w) => w.kind == WindowKind.money, orElse: () => ws.first);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('${account.label} · ${account.platform}',
                      style: t.textTheme.titleSmall),
                ),
                _StatusDot(status: account.status),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: '详情',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DetailPage(
                        state: state,
                        accountId: account.id,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.chevron_right, size: 18),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: '删除',
                  onPressed: () => state.removeAccount(account.id),
                  icon: const Icon(Icons.close, size: 16),
                ),
              ],
            ),
            if (state.lastErrorByAccount[account.id] != null)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 2),
                child: Text(
                  state.lastErrorByAccount[account.id]!.$1,
                  style: t.textTheme.labelSmall
                      ?.copyWith(color: t.colorScheme.error),
                ),
              ),
            if (primary != null && account.status != 'ok' && account.lastOkAt != null)
              Text('上次成功：${_ago(DateTime.fromMillisecondsSinceEpoch(account.lastOkAt!))}',
                  style: t.textTheme.labelSmall),
            if (primary == null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text('暂无数据', style: t.textTheme.bodySmall),
              )
            else if (primary.metric == 'models')
              Text('可见模型：${primary.limitValue?.toInt() ?? '—'} 个 · 余额未提供',
                  style: t.textTheme.bodyMedium)
            else ...[
              const SizedBox(height: 2),
              Hero(
                tag: 'amount_${account.id}',
                child: AnimatedMoney(
                  value: primary.remaining,
                  unit: primary.unit,
                  style: t.textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              if (primary.kind == WindowKind.credits) ...[
                const SizedBox(height: 2),
                Text(
                  '≈ ¥${state.estimateFor(primary).toStringAsFixed(2)}'
                  '（${rateInfoFor(account.platform, rates: state.creditRates).rate} 元/积分）',
                  style: t.textTheme.labelSmall,
                ),
              ],
              if (primary.remainingRatio != null) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: primary.remainingRatio,
                    minHeight: 6,
                    backgroundColor: t.colorScheme.surfaceContainerHighest,
                    color: _ratioColor(t, primary.remainingRatio!),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '已用 ${primary.used?.toStringAsFixed(2) ?? '?'} / ${primary.limitValue?.toStringAsFixed(2) ?? '?'}',
                  style: t.textTheme.labelSmall,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'ok' => Colors.green,
      'expired' => Colors.orange,
      'blocked' => Colors.red,
      'limited' => Colors.amber,
      _ => Colors.grey,
    };
    return Container(
      width: 8,
      height: 8,
      margin: const EdgeInsets.only(right: 6),
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

String _updatedText(AppState state) {
  final at = state.lastRefresh;
  if (at == null) {
    final persisted = state.lastRefreshAt;
    if (persisted == null) return '尚未刷新';
    return '更新于 ${_ago(DateTime.fromMillisecondsSinceEpoch(persisted))}';
  }
  return '更新于 ${_ago(at)}';
}

String _ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 60) return '刚刚';
  if (d.inMinutes < 60) return '${d.inMinutes} 分钟前';
  if (d.inHours < 24) return '${d.inHours} 小时前';
  return '${d.inDays} 天前';
}

Color _ratioColor(ThemeData t, double r) {
  if (r < 0.2) return t.colorScheme.error;
  if (r < 0.5) return Colors.amber;
  return Colors.green;
}

/// 供「添加平台」使用：已注册平台 + 计划中的平台。
List<({String id, String name, bool ready})> platformOptions() {
  final registry = buildDefaultRegistry();
  return [
    for (final p in registry.all) (id: p.id, name: p.displayName, ready: true),
    for (final e in plannedProviders.entries)
      (id: e.key, name: e.value, ready: false),
  ];
}