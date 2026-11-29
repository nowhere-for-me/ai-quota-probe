import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../backup/backup.dart';
import '../logs/log_panel_page.dart';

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
            onTap: () => _export(context),
          ),
          ListTile(
            leading: const Icon(Icons.download),
            title: const Text('导入备份'),
            subtitle: const Text('从剪贴板读取加密文本'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _import(context),
          ),
          const Divider(),
          const _SectionHeader('开发者'),
          ListTile(
            leading: const Icon(Icons.receipt_long),
            title: const Text('刷新日志'),
            subtitle: Text('${state.logs.length} 条 · 仅存内存'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => LogPanelPage(state: state),
              ),
            ),
          ),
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
            subtitle: Text('聚核 0.1.0 · ${t.brightness.name}'),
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

  Future<void> _export(BuildContext context) async {
    final pw = await _askPassword(context, '设置备份口令', '口令丢失后备份无法恢复');
    if (pw == null || pw.isEmpty) return;
    final text = await state.backupStore.exportJson(pw);
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('已复制到剪贴板（${text.length} 字符），请自行妥善保存'),
    ));
  }

  Future<void> _import(BuildContext context) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = data?.text?.trim();
    if (raw == null || raw.isEmpty) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('剪贴板里没有备份内容')),
      );
      return;
    }
    if (!context.mounted) return;
    final pw = await _askPassword(context, '输入备份口令', '');
    if (pw == null) return;
    try {
      final n = await state.backupStore.importJson(raw, pw);
      await state.load();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('已导入 $n 个账号')));
    } on BackupException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<String?> _askPassword(
    BuildContext context,
    String title,
    String helper,
  ) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          obscureText: true,
          autofocus: true,
          decoration: InputDecoration(labelText: '口令', helperText: helper),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text),
            child: const Text('确定'),
          ),
        ],
      ),
    );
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