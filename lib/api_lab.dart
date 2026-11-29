import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ApiLabPage extends StatefulWidget {
  const ApiLabPage({super.key});

  @override
  State<ApiLabPage> createState() => _ApiLabPageState();
}

class _ApiLabPageState extends State<ApiLabPage> {
  final _urlCtrl = TextEditingController(
    text: 'https://api.deepseek.com/user/balance',
  );
  final _headersCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();
  String _method = 'GET';
  String _output = '填 URL 和 Header 后点「发送」。\n\n示例 Header：\nAuthorization: Bearer sk-xxxx';
  bool _busy = false;

  @override
  void dispose() {
    _urlCtrl.dispose();
    _headersCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  Map<String, String> _parseHeaders(String raw) {
    final map = <String, String>{};
    for (final line in raw.split('\n')) {
      final t = line.trim();
      if (t.isEmpty || !t.contains(':')) continue;
      final i = t.indexOf(':');
      map[t.substring(0, i).trim()] = t.substring(i + 1).trim();
    }
    return map;
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 20),
      validateStatus: (_) => true,
    ));
    final sw = Stopwatch()..start();
    try {
      final res = await dio.request<String>(
        _urlCtrl.text.trim(),
        data: _method == 'GET' || _bodyCtrl.text.trim().isEmpty
            ? null
            : _bodyCtrl.text.trim(),
        options: Options(
          method: _method,
          headers: _parseHeaders(_headersCtrl.text),
          responseType: ResponseType.plain,
        ),
      );
      sw.stop();
      final headers = res.headers.map.map((k, v) => MapEntry(k, v.join(', ')));
      final out = StringBuffer()
        ..writeln('${res.statusCode}  ${sw.elapsedMilliseconds} ms')
        ..writeln('── headers ──')
        ..writeln(const JsonEncoder.withIndent('  ')
            .convert(headers)
            .replaceAll('"', ''))
        ..writeln('── body ──')
        ..writeln(res.data ?? '');
      setState(() => _output = out.toString());
    } catch (e) {
      sw.stop();
      setState(() => _output = 'ERROR after ${sw.elapsedMilliseconds}ms\n$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('接口探针'),
        actions: [
          IconButton(
            tooltip: '复制结果',
            onPressed: () => Clipboard.setData(ClipboardData(text: _output)),
            icon: const Icon(Icons.copy),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Row(
            children: [
              DropdownButton<String>(
                value: _method,
                items: const [
                  DropdownMenuItem(value: 'GET', child: Text('GET')),
                  DropdownMenuItem(value: 'POST', child: Text('POST')),
                ],
                onChanged: (v) => setState(() => _method = v ?? 'GET'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _urlCtrl,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'URL',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _headersCtrl,
            minLines: 2,
            maxLines: 5,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: const InputDecoration(
              labelText: 'Headers（一行一个 K: V）',
              border: OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _bodyCtrl,
            minLines: 2,
            maxLines: 5,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: const InputDecoration(
              labelText: 'Body（POST 时用，JSON）',
              border: OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : _send,
                icon: const Icon(Icons.send, size: 16),
                label: Text(_busy ? '发送中…' : '发送'),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () {
                  _headersCtrl.clear();
                  _bodyCtrl.clear();
                  _urlCtrl.text = 'https://api.deepseek.com/user/balance';
                },
                child: const Text('清空'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: SelectableText(
              _output,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}