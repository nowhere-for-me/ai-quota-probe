import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// 中转站「用网页登录态读余额」。
///
/// 有些站（new-api 系）的 `/api/user/self` 只认登录会话，不认 API Key。
/// 这里在 App 内登录后，用同源 fetch 带上 Cookie 去读，把原始 JSON 显示出来。
class WebBalancePage extends StatefulWidget {
  const WebBalancePage({
    super.key,
    required this.baseUrl,
    required this.title,
    this.paths = const [
      '/api/user/self',
      '/v1/dashboard/billing/subscription',
      '/v1/credits',
    ],
  });

  final String baseUrl;
  final String title;

  /// 要尝试的接口路径，按顺序逐个请求并展示原始返回。
  final List<String> paths;

  @override
  State<WebBalancePage> createState() => _WebBalancePageState();
}

class _WebBalancePageState extends State<WebBalancePage> {
  InAppWebViewController? _controller;
  bool _loaded = false;
  bool _busy = false;
  final List<String> _results = [];

  String _script(String path) => '''
(async () => {
  try {
    const r = await fetch('$path', { method: 'GET', credentials: 'include', cache: 'no-store' });
    const t = await r.text();
    return JSON.stringify({ path: '$path', status: r.status, body: t.slice(0, 600) });
  } catch (e) {
    return JSON.stringify({ path: '$path', status: 0, error: String(e) });
  }
})()
''';

  Future<void> _read() async {
    if (_busy || !_loaded) return;
    setState(() {
      _busy = true;
      _results.clear();
    });
    try {
      for (final p in widget.paths) {
        final raw = await _controller!.evaluateJavascript(source: _script(p));
        setState(() => _results.add(_pretty(raw.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _pretty(String raw) {
    try {
      final m = jsonDecode(raw) as Map;
      final body = (m['body'] ?? m['error'] ?? '').toString();
      return '${m['path']}  →  HTTP ${m['status']}\n$body';
    } catch (_) {
      return raw;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            color: t.colorScheme.surfaceContainerHighest,
            child: Text(
              _loaded ? '已加载，登录后点「读取余额」' : '正在加载站点…',
              style: t.textTheme.bodySmall,
            ),
          ),
          Expanded(
            flex: 3,
            child: InAppWebView(
              initialUrlRequest: URLRequest(url: WebUri(widget.baseUrl)),
              onWebViewCreated: (c) => _controller = c,
              onLoadStop: (_, __) => setState(() => _loaded = true),
            ),
          ),
          if (_results.isNotEmpty)
            Expanded(
              flex: 2,
              child: ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: _results.length,
                separatorBuilder: (_, __) => const Divider(height: 16),
                itemBuilder: (_, i) => SelectableText(
                  _results[i],
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: (_busy || !_loaded) ? null : _read,
            icon: _busy
                ? const SizedBox(
                    width: 16, height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.download, size: 18),
            label: Text(_busy ? '读取中…' : '读取余额'),
          ),
        ),
      ),
    );
  }
}
