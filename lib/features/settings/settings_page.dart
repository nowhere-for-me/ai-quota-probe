import 'package:flutter/material.dart';

import '../debug/debug_page.dart';

/// 设置页：S1 只放分组骨架，具体项在 S2/S16 接。
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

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
            subtitle: const Text('按币种手填，未填的币种不折算'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _todo(context, '汇率设置'),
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

  void _todo(BuildContext context, String name) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$name 还没实现（后续步骤）')),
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