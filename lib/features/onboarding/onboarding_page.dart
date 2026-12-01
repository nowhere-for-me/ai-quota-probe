import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../providers/registry.dart';
import '../../widgets/motion.dart';
import '../../state/app_state.dart';

/// 首启引导：欢迎 → 隐私 → 选平台 → 添加第一个账号。
/// 每一步都能跳过；跳过后首页给空状态，随时可补。
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, required this.state});

  final AppState state;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _pc = PageController();
  final _keyCtrl = TextEditingController();
  final _labelCtrl = TextEditingController(text: '主号');
  final Set<String> _selected = {};
  int _page = 0;
  bool _privacyOk = false;
  String? _platform;
  bool _busy = false;
  String? _error;

  static const _total = 4;

  @override
  void dispose() {
    _pc.dispose();
    _keyCtrl.dispose();
    _labelCtrl.dispose();
    super.dispose();
  }

  void _go(int i) {
    setState(() => _page = i);
    _pc.animateToPage(i,
        duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
  }

  Future<void> _finish() async {
    await widget.state.completeOnboarding();
  }

  Future<void> _saveAccount() async {
    final p = _platform;
    final key = _keyCtrl.text.trim();
    if (p == null) {
      setState(() => _error = '先选一个平台');
      return;
    }
    if (key.isEmpty) {
      setState(() => _error = '把 API Key 粘进来，或者点「稍后再说」');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.state.addAccount(
        platform: p,
        label: _labelCtrl.text.trim().isEmpty ? '主号' : _labelCtrl.text.trim(),
        secret: key,
      );
      await _finish();
    } catch (_) {
      if (mounted) setState(() => _error = '保存失败，请检查所选平台和凭据。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _canNext => switch (_page) {
        1 => _privacyOk,
        2 => _selected.isNotEmpty,
        _ => true,
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _finish,
                child: const Text('跳过'),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pc,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _welcome(),
                  _privacy(),
                  _platforms(),
                  _account(),
                ],
              ),
            ),
            _footer(),
          ],
        ),
      ),
    );
  }

  Widget _welcome() {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [cs.primaryContainer, cs.surface],
        ),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 12, 28, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: _logo(cs)),
            const SizedBox(height: 30),
            StaggeredIn(
              index: 0,
              child: Text('聚核',
                  style: t.textTheme.titleMedium
                      ?.copyWith(color: cs.primary, letterSpacing: 4)),
            ),
            const SizedBox(height: 6),
            StaggeredIn(
              index: 1,
              child: Text(
                '把所有 AI 余额\n收进一处',
                style: t.textTheme.displaySmall
                    ?.copyWith(height: 1.15, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 14),
            StaggeredIn(
              index: 2,
              child: Text(
                '余额、积分、配额，一屏看完；\n需要时手动点一下签到。',
                style: t.textTheme.bodyLarge
                    ?.copyWith(color: cs.onSurfaceVariant, height: 1.5),
              ),
            ),
            const SizedBox(height: 34),
            for (final (i, item) in _features.indexed)
              StaggeredIn(index: 3 + i, child: _feature(cs, item.$1, item.$2)),
            const SizedBox(height: 20),
            Text('v0.1.0 · 本地优先 · 无服务器',
                style: t.textTheme.labelSmall
                    ?.copyWith(color: cs.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }

  static const _features = <(IconData, String)>[
    (Icons.bolt_outlined, '5 个平台，一屏看完'),
    (Icons.touch_app_outlined, '签到手动点，不偷偷跑'),
    (Icons.lock_outline, '凭据在本机加密保存'),
  ];

  Widget _logo(ColorScheme cs) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.8, end: 1),
        duration: motionDuration(context, 560),
        curve: Curves.easeOutBack,
        builder: (_, v, child) => Transform.scale(scale: v, child: child),
        child: Container(
          width: 104,
          height: 104,
          decoration: BoxDecoration(
            color: cs.primary,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: cs.primary.withValues(alpha: 0.28),
                blurRadius: 26,
                spreadRadius: 6,
              ),
            ],
          ),
          child: Icon(Icons.account_balance_wallet,
              size: 52, color: cs.onPrimary),
        ),
      );

  Widget _feature(ColorScheme cs, IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: cs.primary),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyMedium)),
          ],
        ),
      );

  Widget _privacy() => _pad(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('先说清楚数据在哪',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            const _Bullet('所有 Key 只存这台手机的 Keystore'),
            const _Bullet('没有自建服务器，不采集遥测'),
            const _Bullet('查询时从手机直连所选平台，并使用该平台的凭据认证'),
            const _Bullet('卸载即丢，可手动导出加密备份'),
            const SizedBox(height: 24),
            CheckboxListTile(
              value: _privacyOk,
              onChanged: (v) => setState(() => _privacyOk = v ?? false),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('我了解凭据的保存和使用方式'),
            ),
          ],
        ),
      );

  Widget _platforms() {
    // 中转站要填 baseURL，引导里不列，等进 App 后从「添加平台」加。
    final options = buildDefaultRegistry()
        .all
        .where((p) => p.authKind != AuthKind.relay)
        .toList();
    return _pad(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('你要看哪些平台？',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text('先选一个也行，以后随时能加。',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in options)
                FilterChip(
                  label: Text(p.displayName),
                  selected: _selected.contains(p.id),
                  onSelected: (v) => setState(() {
                    if (v) {
                      _selected.add(p.id);
                    } else {
                      _selected.remove(p.id);
                      if (_platform == p.id) {
                        _platform = null;
                        _keyCtrl.clear();
                      }
                    }
                  }),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _account() {
    final options = buildDefaultRegistry()
        .all
        .where((p) => _selected.contains(p.id))
        .toList();
    if (options.isNotEmpty && _platform == null) _platform = options.first.id;
    return _pad(
      ListView(
        children: [
          Text('添加第一个账号',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text('Key 在本机加密保存；查询时发送给你选择的平台。',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 20),
          DropdownButtonFormField<String>(
            initialValue: _platform,
            decoration: const InputDecoration(
                labelText: '平台', border: OutlineInputBorder(), isDense: true),
            items: [
              for (final p in options)
                DropdownMenuItem(value: p.id, child: Text(p.displayName)),
            ],
            onChanged: _busy ? null : (v) => setState(() {
              if (_platform != v) _keyCtrl.clear();
              _platform = v;
              _error = null;
            }),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _labelCtrl,
            decoration: const InputDecoration(
                labelText: '备注', border: OutlineInputBorder(), isDense: true),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _keyCtrl,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(
                labelText: 'API Key',
                border: OutlineInputBorder(),
                isDense: true),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ],
      ),
    );
  }

  Widget _footer() {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Row(
        children: [
          Row(
            children: [
              for (var i = 0; i < _total; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.only(right: 6),
                  width: i == _page ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == _page
                        ? t.colorScheme.primary
                        : t.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
          const Spacer(),
          if (_page == _total - 1)
            FilledButton(
              onPressed: _busy ? null : _saveAccount,
              child: Text(_busy ? '保存中…' : '保存并开始'),
            )
          else
            FilledButton(
              onPressed: _canNext ? () => _go(_page + 1) : null,
              child: const Text('下一步'),
            ),
        ],
      ),
    );
  }

  Widget _pad(Widget child) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: child,
      );
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.check_circle_outline,
              size: 18, color: t.colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: t.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}