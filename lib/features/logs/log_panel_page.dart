import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../state/app_state.dart';

/// 日志面板：每次刷新的结果、耗时、失败原因。
///
/// 只存内存（最多 200 条），**不落库**——里面可能带平台返回的片段，
/// 没必要留到下次启动。
class LogPanelPage extends StatefulWidget {
  const LogPanelPage({super.key, required this.state});

  final AppState state;

  @override
  State<LogPanelPage> createState() => _LogPanelPageState();
}

class _LogPanelPageState extends State<LogPanelPage> {
  bool _onlyFailures = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        final logs = widget.state.logs
            .where((l) => !_onlyFailures || !l.ok)
            .toList();
        final failed = widget.state.logs.where((l) => !l.ok).length;

        return Scaffold(
          appBar: AppBar(
            title: Text('刷新日志 (${widget.state.logs.length})'),
            actions: [
              IconButton(
                tooltip: '只显示失败',
                onPressed: () => setState(() => _onlyFailures = !_onlyFailures),
                icon: Icon(_onlyFailures
                    ? Icons.filter_alt
                    : Icons.filter_alt_outlined),
              ),
              IconButton(
                tooltip: '复制全部',
                onPressed: widget.state.logs.isEmpty
                    ? null
                    : () async {
                        final text = widget.state.logs
                            .map((l) =>
                                '${_time(l.at)} [${l.ok ? "OK" : "FAIL"}] '
                                '${l.label}(${l.platform})'
                                '${l.elapsedMs != null ? " ${l.elapsedMs}ms" : ""}'
                                '${l.message != null ? " — ${l.message}" : ""}')
                            .join('\n');
                        await Clipboard.setData(ClipboardData(text: text));
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('日志已复制')),
                        );
                      },
                icon: const Icon(Icons.copy_all),
              ),
              IconButton(
                tooltip: '清空',
                onPressed: widget.state.logs.isEmpty
                    ? null
                    : () => widget.state.clearLogs(),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          body: logs.isEmpty
              ? Center(
                  child: Text(
                    widget.state.logs.isEmpty
                        ? '还没有刷新记录\n下拉总览或点刷新后这里会出现'
                        : '没有失败记录',
                    textAlign: TextAlign.center,
                    style: t.textTheme.bodySmall,
                  ),
                )
              : ListView.separated(
                  itemCount: logs.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) => _LogTile(log: logs[i]),
                ),
          bottomNavigationBar: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Text(
              '共 ${widget.state.logs.length} 条，其中 $failed 条失败 · 仅存内存',
              style: t.textTheme.labelSmall,
            ),
          ),
        );
      },
    );
  }
}

class _LogTile extends StatelessWidget {
  const _LogTile({required this.log});
  final RefreshLog log;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return ListTile(
      dense: true,
      leading: Icon(
        log.ok ? Icons.check_circle_outline : Icons.error_outline,
        size: 18,
        color: log.ok ? Colors.green : t.colorScheme.error,
      ),
      title: Row(
        children: [
          Expanded(
            child: Text('${log.label} · ${log.platform}',
                style: t.textTheme.bodyMedium),
          ),
          if (log.elapsedMs != null)
            Text('${log.elapsedMs}ms', style: t.textTheme.labelSmall),
        ],
      ),
      subtitle: Text(
        log.message == null
            ? '成功'
            : '${log.message}  ·  ${_time(log.at)}',
        style: t.textTheme.labelSmall,
      ),
    );
  }
}

String _time(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:'
    '${t.minute.toString().padLeft(2, '0')}:'
    '${t.second.toString().padLeft(2, '0')}';