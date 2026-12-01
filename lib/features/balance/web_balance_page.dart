import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../core/credential_endpoint.dart';
import 'web_balance_summary.dart';

/// Use the web login session only on the configured site's exact origin.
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
  final List<String> paths;

  @override
  State<WebBalancePage> createState() => _WebBalancePageState();
}

class _WebBalancePageState extends State<WebBalancePage> {
  InAppWebViewController? _controller;
  bool _loaded = false;
  bool _busy = false;
  int _navigation = 0;
  final _results = <String>[];

  Future<void> _read() async {
    final base = credentialEndpoint(widget.baseUrl);
    final controller = _controller;
    if (_busy || !_loaded || base == null || controller == null) return;
    final navigation = _navigation;
    bool current() => mounted && navigation == _navigation && _loaded;
    setState(() {
      _busy = true;
      _results.clear();
    });
    try {
      final script = await rootBundle.loadString('assets/web_balance.js');
      for (final path in widget.paths) {
        final fields = webBalanceFields[path];
        if (fields == null) continue;
        if (!current()) return;
        final url = await controller.getUrl();
        if (!current() || !isBalanceOrigin(widget.baseUrl, url?.toString())) return;
        final result = await controller.callAsyncJavaScript(
          functionBody: script,
          arguments: {'origin': base.origin, 'path': path, 'fields': fields.keys.toList()},
        );
        if (!current()) return;
        setState(() => _results.add(formatWebBalance(path, result?.value)));
      }
    } catch (_) {
      if (current()) setState(() => _results.add('读取失败，请返回站点后重试。'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final base = credentialEndpoint(widget.baseUrl);
    if (base == null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: const Center(child: Text('站点地址不安全，请重新添加 HTTPS 站点。')),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            color: t.colorScheme.surfaceContainerHighest,
            child: Text(
              _loaded ? '在 ${base.origin} 登录后点「读取余额」' : '仅能在 ${base.origin} 加载完成后读取',
              style: t.textTheme.bodySmall,
            ),
          ),
          Expanded(
            flex: 3,
            child: InAppWebView(
              initialUrlRequest: URLRequest(url: WebUri(base.toString())),
              onWebViewCreated: (c) => _controller = c,
              onLoadStart: (_, __) {
                if (!mounted) return;
                setState(() {
                  _navigation++;
                  _loaded = false;
                  _results.clear();
                });
              },
              onLoadStop: (_, url) {
                if (mounted) setState(() => _loaded = isBalanceOrigin(widget.baseUrl, url?.toString()));
              },
            ),
          ),
          if (_results.isNotEmpty)
            Expanded(
              flex: 2,
              child: ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: _results.length,
                separatorBuilder: (_, __) => const Divider(height: 16),
                itemBuilder: (_, i) => Text(_results[i]),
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
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.download, size: 18),
            label: Text(_busy ? '读取中…' : '读取余额'),
          ),
        ),
      ),
    );
  }
}
