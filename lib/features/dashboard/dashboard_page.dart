import 'package:flutter/material.dart';

/// 总览页：S1 阶段只有空状态，数据接入在 S5。
class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('总览')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.account_balance_wallet_outlined,
                size: 56,
                color: t.colorScheme.outline,
              ),
              const SizedBox(height: 16),
              Text('还没有添加平台', style: t.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(
                '添加后，这里会显示各家的余额、积分与配额。',
                textAlign: TextAlign.center,
                style: t.textTheme.bodySmall,
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () => _showAddHint(context),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('添加平台'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddHint(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('添加平台', style: Theme.of(ctx).textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text('这一步在 S5 实现：选平台 → 填 Key 或网页登录 → 测试连接。'),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('知道了'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}