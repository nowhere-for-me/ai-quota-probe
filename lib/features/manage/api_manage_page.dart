import 'package:flutter/material.dart';

import '../../core/credential_endpoint.dart';
import '../../core/models.dart';
import '../../state/app_state.dart';
import '../add/add_account_sheet.dart';
import '../balance/web_balance_page.dart';

/// API 管理：账号列表、凭据掩码、增删。
///
/// 进页面前先过密码门：没设过就先设一个，设过就校验。
class ApiManagePage extends StatefulWidget {
  const ApiManagePage({super.key, required this.state});

  final AppState state;

  @override
  State<ApiManagePage> createState() => _ApiManagePageState();
}

class _ApiManagePageState extends State<ApiManagePage> {
  bool _unlocked = false;
  Map<String, String> _masks = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _gate());
  }

  Future<void> _gate() async {
    final ok = await _askPasscode(context, widget.state);
    if (!mounted) return;
    if (!ok) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() => _unlocked = true);
    await _loadMasks();
  }

  Future<void> _loadMasks() async {
    final map = <String, String>{};
    for (final a in widget.state.accounts) {
      map[a.id] = await widget.state.maskedSecret(a.id);
    }
    if (!mounted) return;
    setState(() {
      _masks = map;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    if (!_unlocked) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final accounts = widget.state.accounts;
    return Scaffold(
      appBar: AppBar(
        title: const Text('API 管理'),
        actions: [
          IconButton(
            tooltip: '重新锁定',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.lock_outline),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await showAddAccountSheet(context, widget.state);
          await _loadMasks();
        },
        icon: const Icon(Icons.add),
        label: const Text('添加'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : accounts.isEmpty
              ? Center(
                  child: Text('还没有账号', style: t.textTheme.bodySmall),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
                  itemCount: accounts.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final a = accounts[i];
                    return ListTile(
                      leading: Icon(_iconFor(a)),
                      title: Text('${a.label} · ${a.platform}'),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '凭据：${_masks[a.id] ?? '…'}',
                            style: t.textTheme.labelSmall?.copyWith(
                              fontFamily: 'monospace',
                            ),
                          ),
                          if (a.baseUrl != null)
                            Text('站点：${credentialEndpoint(a.baseUrl!)?.origin ?? '地址无效，请重新添加'}',
                                style: t.textTheme.labelSmall),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (a.platform == 'qwen' || a.platform == 'qwen-bailian')
                            IconButton(
                              tooltip: '网页读额度',
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => WebBalancePage(
                                    baseUrl: 'https://platform.qianwenai.com',
                                    title: '读额度 · ${a.label}',
                                    paths: const [
                                      '/api/v1/usage',
                                      '/api/v2/usage',
                                      '/tokenplan/personal/api/v2/usage',
                                    ],
                                  ),
                                ),
                              ),
                              icon: const Icon(Icons.receipt_long, size: 20),
                            ),
                          if (a.authKind == AuthKind.relay && a.baseUrl != null)
                            IconButton(
                              tooltip: '网页读余额',
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => WebBalancePage(
                                    baseUrl: a.baseUrl!,
                                    title: '读余额 · ${a.label}',
                                  ),
                                ),
                              ),
                              icon: const Icon(Icons.language, size: 20),
                            ),
                          IconButton(
                            tooltip: '删除',
                            onPressed: () => _confirmDelete(a),
                            icon: const Icon(Icons.delete_outline, size: 20),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }

  static IconData _iconFor(Account a) => switch (a.authKind) {
        AuthKind.relay => Icons.swap_horiz,
        AuthKind.session => Icons.lock_open,
        AuthKind.apiKey => Icons.key,
      };

  Future<void> _confirmDelete(Account a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除账号'),
        content: Text('删除「${a.label}」后，凭据会一并从本机移除。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true), child: const Text('删除')),
        ],
      ),
    );
    if (ok != true) return;
    await widget.state.removeAccount(a.id);
    await _loadMasks();
  }
}

/// 密码门：没设过就让用户设一个，设过就校验。
Future<bool> _askPasscode(BuildContext context, AppState state) async {
  if (state.hasPasscode) {
    final input = await _prompt(context, title: '输入密码', confirmToo: false);
    if (input == null) return false;
    final ok = await state.verifyPasscode(input);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('密码不对')));
    }
    return ok;
  }
  final input = await _prompt(
    context,
    title: '第一次使用，请设置密码',
    confirmToo: true,
    helper: '用于保护 API 管理页；忘记后只能清空数据重设',
  );
  if (input == null || input.length < 4) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('密码至少 4 位')));
    }
    return false;
  }
  await state.setPasscode(input);
  return true;
}

/// 单次输入；confirmToo=true 时要求输两次并比对。
Future<String?> _prompt(
  BuildContext context, {
  required String title,
  required bool confirmToo,
  String? helper,
}) {
  final a = TextEditingController();
  final b = TextEditingController();
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: a,
            obscureText: true,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: '密码',
              helperText: helper,
              helperMaxLines: 2,
            ),
          ),
          if (confirmToo) ...[
            const SizedBox(height: 12),
            TextField(
              controller: b,
              obscureText: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: '再输一次'),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
        FilledButton(
          onPressed: () {
            if (confirmToo && a.text != b.text) {
              Navigator.pop(ctx, '');
              return;
            }
            Navigator.pop(ctx, a.text);
          },
          child: const Text('确定'),
        ),
      ],
    ),
  );
}