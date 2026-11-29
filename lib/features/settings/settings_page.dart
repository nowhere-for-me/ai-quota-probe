import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../debug/debug_page.dart';

/// 设置页。
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ListView(
        children: [
          const _SectionHeader('显示'),
          ListTile(
            leading: const Icon(Icons.currency_yuan),
            title: const Text('汇率'),
            subtitle: Text('USD → CNY 按 ${state.usdRate} 折算'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _editRate(context),
          ),
          ListTile(
            leading: const Icon(Icons.timeline),
            title: const Text('历史保留'),
            subtitle: const Text('30 天'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _todo(context, '历史保留'),
          ),
          const Divider(),
          const _SectionHeader('数据'),
          ListTile(
            leading: const Icon(Icons.storage),
            title: const Text('统计'),
            subtitle: Text(
                '${state.accounts.length} 个账号 · ${state.allWindows.length} 个额度窗口'),
          ),
          ListTile(
            leading: const Icon(Icons.upload_file),
            title: const Text('导出备份'),
            subtitle: const Text('口令加密，默认关闭'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _todo(context, '导出备份'),
          ),
          const Divider(),
          const _SectionHeader('开发者'),
          ListTile(
            leading: const Icon(Icons.bug_report_outlined),
            title: const Text('调试台'),
            subtitle: const Text('登录探针 / 接口探针'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const DebugPage()),
            ),
          ),
          const Divider(),
          const _SectionHeader('关于'),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('版本'),
            subtitle: Text('0.1.0 · ${t.brightness.name}'),
          ),
        ],
      ),
    );
  }

  Future<void> _editRate(BuildContext context) async {
    final controller = TextEditingController(text: state.usdRate.toString());
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('美元汇率'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(suffixText: 'CNY / USD'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, double.tryParse(controller.text)),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (v != null && v > 0) state.usdRate = v;
  }

  void _todo(BuildContext context, String name) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$name 还没实现')),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}