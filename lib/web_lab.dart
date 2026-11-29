import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

class _Platform {
  const _Platform(this.name, this.url);
  final String name;
  final String url;
}

const _platforms = <_Platform>[
  _Platform('Qoder 国内', 'https://qoder.cn/'),
  _Platform('WorkBuddy', 'https://www.codebuddy.cn/'),
  _Platform('ZCode / 智谱', 'https://z.ai/'),
  _Platform('Trae', 'https://www.trae.ai/'),
  _Platform('MiniMax', 'https://platform.minimaxi.com/'),
  _Platform('Claude', 'https://claude.ai/'),
  _Platform('ChatGPT', 'https://chatgpt.com/'),
];

class WebLabPage extends StatefulWidget {
  const WebLabPage({super.key});

  @override
  State<WebLabPage> createState() => _WebLabPageState();
}

class _WebLabPageState extends State<WebLabPage> {
  InAppWebViewController? _controller;
  final _urlCtrl = TextEditingController(text: _platforms.first.url);
  String _currentUrl = '';
  String _status = '选择平台并点「打开」';
  int _progress = 0;
  List<Cookie> _cookies = const [];
  Cookie? _lastCookie;

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final url = _urlCtrl.text.trim();
    if (url.isEmpty) return;
    setState(() {
      _status = '打开中…';
      _currentUrl = url;
      _cookies = const [];
    });
    await _controller?.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
  }

  Future<void> _readCookies() async {
    final url = _currentUrl.isEmpty ? _urlCtrl.text.trim() : _currentUrl;
    final list = await CookieManager.instance().getCookies(url: WebUri(url));
    if (!mounted) return;
    setState(() {
      _cookies = list;
      _lastCookie = list.isNotEmpty ? list.first : null;
      _status = list.isEmpty ? '没取到 Cookie（可能未登录或跨域）' : '取到 ${list.length} 条 Cookie';
    });
  }

  Future<void> _extractLocalStorage() async {
    final js = await _controller?.evaluateJavascript(
      source: 'JSON.stringify(Object.fromEntries(Object.entries(localStorage)))',
    );
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('localStorage'),
        content: SingleChildScrollView(
          child: SelectableText(
            (js ?? 'null').toString(),
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> _copySummary() async {
    var ls = 'null';
    try {
      ls = (await _controller?.evaluateJavascript(
        source: 'JSON.stringify(Object.fromEntries(Object.entries(localStorage)))',
      ))?.toString() ??
          'null';
    } catch (_) {}
    final payload = jsonEncode({
      'url': _currentUrl,
      'userAgent': _lastCookie?.name ?? '',
      'cookieCount': _cookies.length,
      'cookies': [
        for (final c in _cookies) {'name': c.name, 'value': c.value, 'domain': c.domain, 'path': c.path}
      ],
      'localStorage': ls,
    });
    await Clipboard.setData(ClipboardData(text: payload));
    if (!mounted) return;
    setState(() => _status = '已复制（${payload.length} 字符）');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('登录探针'),
        bottom: _progress > 0 && _progress < 100
            ? PreferredSize(
                preferredSize: const Size.fromHeight(2),
                child: LinearProgressIndicator(value: _progress / 100),
              )
            : null,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Column(
              children: [
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _platforms.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (_, i) => ActionChip(
                      label: Text(_platforms[i].name),
                      onPressed: () {
                        _urlCtrl.text = _platforms[i].url;
                        _open();
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _urlCtrl,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: '登录页 URL（可改成真实控制台地址）',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(onPressed: _open, child: const Text('打开')),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _currentUrl.isEmpty
                ? Center(
                    child: Text(
                      '点上面的平台开始\n（验证手机 WebView 能不能登录）',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                  )
                : InAppWebView(
                    initialUrlRequest: URLRequest(url: WebUri(_currentUrl)),
                    onWebViewCreated: (c) => _controller = c,
                    onLoadStart: (_, url) {
                      setState(() {
                        _currentUrl = url.toString();
                        _status = '加载中…';
                      });
                    },
                    onLoadStop: (_, url) async {
                      final list = await CookieManager.instance()
                          .getCookies(url: url ?? WebUri(_currentUrl));
                      if (!mounted) return;
                      setState(() {
                        _currentUrl = url.toString();
                        _cookies = list;
                        _status = '已加载；当前 ${list.length} 条 Cookie';
                      });
                    },
                    onProgressChanged: (_, p) => setState(() => _progress = p),
                  ),
          ),
          Material(
            color: theme.colorScheme.surfaceContainerHighest,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_status, style: theme.textTheme.bodySmall),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        OutlinedButton.icon(
                          onPressed: _readCookies,
                          icon: const Icon(Icons.cookie, size: 16),
                          label: const Text('读 Cookie'),
                        ),
                        const SizedBox(width: 6),
                        OutlinedButton.icon(
                          onPressed: _extractLocalStorage,
                          icon: const Icon(Icons.storage, size: 16),
                          label: const Text('LS'),
                        ),
                        const SizedBox(width: 6),
                        FilledButton.tonalIcon(
                          onPressed: _copySummary,
                          icon: const Icon(Icons.copy, size: 16),
                          label: const Text('复制'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}