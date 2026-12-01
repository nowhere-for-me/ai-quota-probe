import 'package:flutter/material.dart';

import '../../checkin/token_capture.dart';
import '../../checkin/web_session.dart';

import '../../state/app_state.dart';
import '../../checkin/platforms.dart';
import '../../checkin/platform.dart';
import '../login/web_login_page.dart';
import '../login/workbuddy_login_page.dart';
import '../../checkin/workbuddy_oauth.dart';
import '../../providers/identify.dart';
import '../dashboard/dashboard_page.dart' show platformOptions;

Future<void> showAddAccountSheet(BuildContext context, AppState state) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(child: AddAccountSheet(state: state)),
    ),
  );
}

class AddAccountSheet extends StatefulWidget {
  const AddAccountSheet({super.key, required this.state});
  final AppState state;

  @override
  State<AddAccountSheet> createState() => _AddAccountSheetState();
}

class _AddAccountSheetState extends State<AddAccountSheet> {
  final _label = TextEditingController(text: '主号');
  final _secret = TextEditingController();
  final _baseUrl = TextEditingController();
  final _quotaPerUnit = TextEditingController(text: '500000');
  String? _platform;
  bool _busy = false;
  String? _error;

  bool get _isRelay => _platform == 'relay';

  CheckinPlatform? get _checkinPlatform {
    final id = _platform;
    if (id == null) return null;
    return CheckinPlatforms().byId(id);
  }

  void _identify() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(describeIdentify(identifyKey(_secret.text)))),
    );
  }

  void _selectPlatform(String? next) {
    if (next == _platform) return;
    setState(() {
      // A key already associated with a destination must not follow a switch.
      if (_platform != null) _secret.clear();
      _baseUrl.clear();
      _platform = next;
      _error = null;
    });
  }

  Future<void> _workbuddyLogin() async {
    final cred = await Navigator.of(context).push<WorkBuddyCredential>(
      MaterialPageRoute<WorkBuddyCredential>(
        builder: (_) => const WorkBuddyLoginPage(),
      ),
    );
    if (cred == null || !mounted) return;
    setState(() {
      _secret.text = cred.encode();
      _error = null;
      if (cred.nickname != null && cred.nickname!.isNotEmpty) {
        _label.text = cred.nickname!;
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已登录${cred.nickname == null ? '' : '：${cred.nickname}'}')),
    );
  }

  Future<void> _loginAndFill() async {
    final cp = _checkinPlatform;
    if (cp == null) return;
    final cred = await Navigator.of(context).push<CapturedCredential>(
      MaterialPageRoute<CapturedCredential>(
        builder: (_) => WebLoginPage(
          platform: cp.displayName,
          loginUrl: cp.loginUrl,
        ),
      ),
    );
    if (cred == null || !mounted) return;
    setState(() {
      _secret.text = cred.token;
      _error = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已填入凭据（来源：${cred.from}）')),
    );
  }

  @override
  void dispose() {
    _label.dispose();
    _secret.dispose();
    _baseUrl.dispose();
    _quotaPerUnit.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final platform = _platform;
    final secret = _secret.text.trim();
    if (platform == null) {
      setState(() => _error = '先选一个平台');
      return;
    }
    final webMode = _platform != null &&
        webCheckinConfigs.containsKey(_platform);
    if (secret.isEmpty && !webMode) {
      setState(() => _error = '把 API Key 粘进来');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.state.addAccount(
        platform: platform,
        label: _label.text.trim().isEmpty ? '默认' : _label.text.trim(),
        secret: secret.isEmpty && webMode ? 'web-session' : secret,
        baseUrl: _isRelay ? _baseUrl.text.trim() : null,
        quotaPerUnit: _isRelay
            ? double.tryParse(_quotaPerUnit.text.trim())
            : null,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() => _error = '保存失败，请检查平台、凭据和站点地址。');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final registered = platformOptions();
    final options = [
      ...registered,
      for (final c in CheckinPlatforms().all)
        if (!registered.any((p) => p.id == c.provider))
          (id: c.provider, name: '${c.displayName}（签到）', ready: true),
    ];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('添加平台', style: t.textTheme.titleMedium),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _platform,
              decoration: const InputDecoration(
                labelText: '平台',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                for (final o in options)
                  DropdownMenuItem(
                    value: o.id,
                    enabled: o.ready,
                    child: Text(o.ready ? o.name : '${o.name}（未接入）'),
                  ),
              ],
              onChanged: _busy ? null : _selectPlatform,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _label,
              decoration: const InputDecoration(
                labelText: '备注',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            if (_platform == 'workbuddy') ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '点「扫码登录」，在打开的页面里登录即可，凭据会自动填入。'
                  '登录后可同时看到积分与签到。',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
            ],
            if (_platform == 'workbuddy') ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _busy ? null : _workbuddyLogin,
                icon: const Icon(Icons.qr_code_2, size: 18),
                label: const Text('扫码登录 WorkBuddy'),
              ),
            ] else if (_checkinPlatform != null) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _busy ? null : _loginAndFill,
                icon: const Icon(Icons.login, size: 18),
                label: Text('在 App 内登录 ${_checkinPlatform!.displayName}'),
              ),
            ],
            TextField(
              controller: _secret,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'API Key / Token',
                helperText: '凭据在本机加密保存，查询时用于向所选平台认证。',
                helperMaxLines: 2,
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            if (_platform == null)
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _secret,
                builder: (_, value, __) => value.text.trim().isEmpty
                    ? const SizedBox.shrink()
                    : TextButton.icon(
                        onPressed: _busy ? null : _identify,
                        icon: const Icon(Icons.search, size: 16),
                        label: const Text('本机识别 Key 格式（不联网）'),
                      ),
              ),
            if (_isRelay) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _baseUrl,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Base URL',
                  hintText: 'https://api.example.com',
                  helperText: '填可信 HTTPS 站点，不含凭据或查询参数。',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _quotaPerUnit,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: '额度换算系数（可留空）',
                  helperText: '留空则自动读站点的 quota_per_unit；读不到按 500000',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: TextStyle(color: t.colorScheme.error)),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : _save,
                    child: Text(_busy ? '保存并测试中…' : '保存并测试'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}