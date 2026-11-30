import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';

import '../../backup/backup.dart';
import '../../core/app_version.dart';
import '../../core/valuation.dart';
import '../../services/update_check.dart';
import '../logs/log_panel_page.dart';
import '../manage/api_manage_page.dart';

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
          ListTile(
            leading: const Icon(Icons.calculate_outlined),
            title: const Text('积分估值'),
            subtitle: Text(
                '${state.creditRates.length} 个自定义单价 · 其余用默认值'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _openRates(context),
          ),
          ListTile(
            leading: const Icon(Icons.key_outlined),
            title: const Text('API 管理'),
            subtitle: const Text('查看/删除账号与凭据（需密码）'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => ApiManagePage(state: state),
              ),
            ),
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
            subtitle: Text('聚核 $appVersion · ${t.brightness.name}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => checkAndPromptUpdate(context),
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

  Future<void> _openRates(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _RateSheet(state: state),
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

/// 积分单价编辑：默认值与来源一并展示，避免「这个数字哪来的」。
class _RateSheet extends StatelessWidget {
  const _RateSheet({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final platforms = {...defaultRates.keys, ...state.creditRates.keys}.toList();
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('积分估值', style: t.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('同一平台不同套餐单价差 2~3 倍，这里的值只用于估算。',
                style: t.textTheme.bodySmall),
            const SizedBox(height: 12),
            for (final p in platforms)
              Builder(builder: (ctx) {
                final info = rateInfoFor(p, rates: state.creditRates);
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(p),
                  subtitle: Text('${info.source}'),
                  trailing: Text('¥${info.rate}',
                      style: t.textTheme.titleSmall),
                  onTap: () => _edit(context, p, info.rate),
                );
              }),
            const SizedBox(height: 8),
            Text(
              '默认值来源：WorkBuddy 高级版 ¥140/9000 积分；Trae Pro ¥89/4000 积分。',
              style: t.textTheme.labelSmall,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _edit(BuildContext context, String platform, double current) async {
    final c = TextEditingController(text: '$current');
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$platform 单价'),
        content: TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: '元 / 积分',
            helperText: '留空表示恢复默认值',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, double.tryParse(c.text.trim())),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (v != null) await state.setCreditRate(platform, v > 0 ? v : null);
  }
}


/// 检查更新：有新版本就弹窗，按钮直接打开下载页。
Future<void> checkAndPromptUpdate(BuildContext context, {bool silent = false}) async {
  final dio = Dio();
  final rel = await fetchLatestRelease(dio);
  if (!context.mounted) return;
  if (rel == null || !isNewer(rel.version, appVersion)) {
    if (!silent) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已是最新版本（$appVersion）')),
      );
    }
    return;
  }
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('发现新版本 ${rel.version}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 320),
        child: SingleChildScrollView(
          child: Text(rel.body.isEmpty ? '（无更新说明）' : rel.body,
              style: const TextStyle(fontSize: 12)),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('稍后'),
        ),
        FilledButton(
          onPressed: () {
            Navigator.pop(ctx);
            final url = rel.apkUrl ?? rel.pageUrl;
            if (url.isNotEmpty) launchUrl(Uri.parse(url));
          },
          child: const Text('去下载'),
        ),
      ],
    ),
  );
}
