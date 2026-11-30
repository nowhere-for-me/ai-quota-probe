import 'package:flutter/material.dart';

import '../../checkin/models.dart';
import '../../checkin/web_session.dart';
import 'web_checkin_page.dart';
import '../../state/app_state.dart';

/// 签到页：列出可签到的账号，手动触发。
class CheckinPage extends StatelessWidget {
  const CheckinPage({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final accounts = state.checkinAccounts;
        return Scaffold(
          appBar: AppBar(
            title: const Text('签到'),
            actions: [
              if (accounts.isNotEmpty)
                TextButton.icon(
                  onPressed: state.checkinRunning ? null : state.runAllCheckins,
                  icon: state.checkinRunning
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.done_all, size: 18),
                  label: Text(state.checkinRunning ? '进行中' : '全部签到'),
                ),
            ],
          ),
          body: accounts.isEmpty
              ? _empty(context)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '手动触发，不会后台自动跑。'
                        '先查「今天是否已领」，已领不会重复请求。',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final a in accounts) _row(context, a),
                  ],
                ),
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
            Icon(Icons.verified_outlined, size: 56, color: t.colorScheme.outline),
            const SizedBox(height: 16),
            Text('还没有可签到的账号', style: t.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              '添加 WorkBuddy 或 Trae 账号后，这里会出现领取按钮。',
              textAlign: TextAlign.center,
              style: t.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, account) {
    final t = Theme.of(context);
    final platform = state.checkins.byId(account.platform)!;
    final result = state.checkinResults[account.id];
    final color = switch (result?.status) {
      CheckinStatus.ok => Colors.green,
      CheckinStatus.already => Colors.blueGrey,
      CheckinStatus.captcha => Colors.orange,
      CheckinStatus.expired => Colors.orange,
      CheckinStatus.blocked => Colors.red,
      CheckinStatus.failed => t.colorScheme.error,
      _ => t.colorScheme.outline,
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(account.label, style: t.textTheme.titleSmall),
                      const SizedBox(width: 6),
                      Text(platform.displayName, style: t.textTheme.labelSmall),
                      if (!platform.verified) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: t.colorScheme.tertiaryContainer,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text('未验证',
                              style: t.textTheme.labelSmall?.copyWith(
                                fontSize: 9,
                                color: t.colorScheme.onTertiaryContainer,
                              )),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    result == null
                        ? '还没点过'
                        : '${result.status.label}'
                            '${result.gain != null ? ' +${result.gain!.toStringAsFixed(0)}' : ''}'
                            '${result.gain != null ? '（≈¥${state.gainToCny(account.platform, result.gain).toStringAsFixed(2)}）' : ''}'
                            '${result.message != null ? ' · ${result.message}' : ''}',
                    style: t.textTheme.labelSmall?.copyWith(color: color),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // 主路径：用已保存的凭据走接口
            FilledButton.tonal(
              onPressed: state.checkinRunning
                  ? null
                  : () => state.runCheckin(account.id),
              child: const Text('签到'),
            ),
            // 备用：网页会话（凭据失效但网页还登着时用）
            if (webCheckinConfigs.containsKey(account.platform))
              IconButton(
                tooltip: '网页签到（备用）',
                onPressed: state.checkinRunning
                    ? null
                    : () async {
                        final cfg = webCheckinConfigs[account.platform]!;
                        final r = await Navigator.of(context)
                            .push<CheckinResult>(MaterialPageRoute(
                          builder: (_) => WebCheckinPage(
                            config: cfg,
                            title: '网页签到 · ${account.label}',
                          ),
                        ));
                        if (r != null) {
                          await state.recordCheckinResult(account.id, r);
                        }
                      },
                icon: const Icon(Icons.language, size: 18),
              ),
          ],
        ),
      ),
    );
  }
}