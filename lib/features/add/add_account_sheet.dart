import 'package:flutter/material.dart';

import '../../state/app_state.dart';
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
      child: AddAccountSheet(state: state),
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
  String? _platform;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    _secret.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final platform = _platform;
    final secret = _secret.text.trim();
    if (platform == null) {
      setState(() => _error = '先选一个平台');
      return;
    }
    if (secret.isEmpty) {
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
        secret: secret,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final options = platformOptions();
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
              onChanged: (v) => setState(() => _platform = v),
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
            TextField(
              controller: _secret,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'API Key',
                helperText: '只存在这台手机的 Keystore 里，不会上传',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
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