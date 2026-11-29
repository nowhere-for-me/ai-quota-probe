import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../checkin/token_capture.dart';

/// 网页登录页：在 App 内登录，然后一键抓取凭据。
///
/// 只做「登录 + 读 localStorage/Cookie」，不模拟任何业务点击。
class WebLoginPage extends StatefulWidget {
  const WebLoginPage({
    super.key,
    required this.platform,
    required this.loginUrl,
  });

  final String platform;
  final String loginUrl;

  @override
  State<WebLoginPage> createState() => _WebLoginPageState();
}

class _WebLoginPageState extends State<WebLoginPage> {
  InAppWebViewController? _controller;
  String _url = '';
  bool _scanning = false;

  Future<void> _scan() async {
    setState(() => _scanning = true);
    try {
      final storage = await _readLocalStorage();
      final cookie = await _readCookies();
      final result = analyzeCapture(storage: storage, cookieHeader: cookie);

      if (!mounted) return;
      if (result.credentials.isEmpty) {
        setState(() => _scanning = false);
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('没识别到凭据'),
            content: const Text(
              '可能是还没登录完成，或者这个站点把 token 存在别处。\n'
              '先确认页面已经进到「已登录」状态，再点一次。',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('知道了'),
              )
            ],
          ),
        );
        return;
      }
      await _pick(result.credentials);
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<Map<String, String>> _readLocalStorage() async {
    final raw = await _controller?.evaluateJavascript(
      source: 'JSON.stringify(Object.fromEntries(Object.entries(localStorage)))',
    );
    if (raw == null) return {};
    final decoded = raw.toString();
    if (decoded.trim().isEmpty || decoded == 'null') return {};
    try {
      final map = jsonDecode(decoded);
      if (map is! Map) return {};
      return {
        for (final e in map.entries) e.key.toString(): '${e.value}',
      };
    } catch (_) {
      return {};
    }
  }

  Future<String> _readCookies() async {
    final cookies =
        await CookieManager.instance().getCookies(url: WebUri(_url));
    return cookies.map((c) => '${c.name}=${c.value}').join('; ');
  }

  Future<void> _pick(List<CapturedCredential> list) async {
    final chosen = await showModalBottomSheet<CapturedCredential>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                '识别到 ${list.length} 个凭据，选一个',
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
            ),
            for (final c in list)
              ListTile(
                dense: true,
                leading: const Icon(Icons.key, size: 18),
                title: Text(c.from, style: const TextStyle(fontSize: 13)),
                subtitle: Text(
                  c.toString(),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                ),
                onTap: () => Navigator.pop(ctx, c),
              ),
          ],
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    Navigator.pop(context, chosen);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('登录 ${widget.platform}'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(18),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              _url.isEmpty ? widget.loginUrl : _url,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
        ),
      ),
      body: InAppWebView(
        initialUrlRequest: URLRequest(url: WebUri(widget.loginUrl)),
        onWebViewCreated: (c) => _controller = c,
        onLoadStop: (_, url) => setState(() => _url = url.toString()),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '登录完成后点下面按钮。只读取 localStorage 与 Cookie，不会做任何点击操作。',
                style: Theme.of(context).textTheme.labelSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _scanning ? null : _scan,
                  icon: _scanning
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.key_outlined, size: 18),
                  label: Text(_scanning ? '读取中…' : '我已登录，读取凭据'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
