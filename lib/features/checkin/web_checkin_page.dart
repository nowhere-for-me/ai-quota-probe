import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../checkin/models.dart';
import '../../checkin/web_session.dart';

/// 网页会话签到：加载站点 → 等 Cookie 就绪 → 用同源 fetch 调签到接口。
///
/// 返回 [CheckinResult]；用户可直接关掉，不影响已有数据。
class WebCheckinPage extends StatefulWidget {
  const WebCheckinPage({
    super.key,
    required this.config,
    required this.title,
  });

  final WebCheckinConfig config;
  final String title;

  @override
  State<WebCheckinPage> createState() => _WebCheckinPageState();
}

class _WebCheckinPageState extends State<WebCheckinPage> {
  InAppWebViewController? _controller;
  String _stage = '正在加载站点…';
  bool _loaded = false;
  bool _busy = false;
  String? _error;

  Future<void> _run() async {
    if (_busy || !_loaded) return;
    setState(() {
      _busy = true;
      _error = null;
      _stage = '正在检查今天是否已领…';
    });
    try {
      final statusRaw = await _controller!.evaluateJavascript(
        source: buildFetchScript(widget.config.statusPath),
      );
      final status = parseFetchResult(statusRaw.toString());
      final decision = decideFromStatus(status);

      if (decision == WebCheckinDecision.expired) {
        setState(() {
          _stage = '登录已过期';
          _error = '这个站点还没登录，或者会话过期了。先在上面登录一次再试。';
        });
        return;
      }
      if (decision == WebCheckinDecision.noActivity) {
        _finish(const CheckinResult(CheckinStatus.skipped, message: '该站暂无签到活动'));
        return;
      }
      if (decision == WebCheckinDecision.already) {
        _finish(const CheckinResult(CheckinStatus.already, message: '今天已签到'));
        return;
      }
      if (decision == WebCheckinDecision.failed) {
        setState(() {
          _stage = '状态查询失败';
          _error = _describe(status);
        });
        return;
      }

      // 顺手读一次积分（有的平台签到和积分是分开的接口）
      if (widget.config.usagePath != null) {
        setState(() => _stage = '正在读取积分…');
      }
      setState(() => _stage = '正在领取…');
      final claimRaw = await _controller!.evaluateJavascript(
        source: buildFetchScript(widget.config.claimPath),
      );
      final claim = readClaim(parseFetchResult(claimRaw.toString()));
      String extra = '';
      final usagePath = widget.config.usagePath;
      if (usagePath != null) {
        try {
          final usageRaw = await _controller!.evaluateJavascript(
            source: buildFetchScript(usagePath),
          );
          final c = readCredits(parseFetchResult(usageRaw.toString()));
          if (c.remaining != null) {
            extra = ' · 剩余积分 ${c.remaining!.toStringAsFixed(0)}'
                '${c.total != null ? '/${c.total!.toStringAsFixed(0)}' : ''}';
          }
        } catch (_) {}
      }
      if (claim.ok) {
        _finish(CheckinResult(
          CheckinStatus.ok,
          gain: claim.gain,
          message: '${claim.message}$extra',
        ));
      } else if (claim.already) {
        _finish(CheckinResult(CheckinStatus.already, message: '今天已签到$extra'));
      } else {
        setState(() {
          _stage = '领取失败';
          _error = '${claim.message} · ${_describe(parseFetchResult(claimRaw.toString()))}';
        });
      }
    } catch (e) {
      setState(() {
        _stage = '出错了';
        _error = '$e';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 把原始返回压成一行，失败时给用户看，便于定位是未登录还是字段变了。
  String _describe(WebFetchResult r) {
    if (!r.ok) return r.error ?? '请求失败';
    final body = r.body.toString();
    final clip = body.length > 160 ? '${body.substring(0, 160)}…' : body;
    return 'HTTP ${r.status} $clip';
  }

  void _finish(CheckinResult result) {
    Navigator.pop(context, result);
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_stage, style: t.textTheme.bodySmall),
                if (_error != null) ...[
                  const SizedBox(height: 4),
                  Text(_error!,
                      style: t.textTheme.bodySmall
                          ?.copyWith(color: t.colorScheme.error)),
                ],
              ],
            ),
          ),
          Expanded(
            child: InAppWebView(
              initialUrlRequest:
                  URLRequest(url: WebUri(widget.config.origin)),
              onWebViewCreated: (c) => _controller = c,
              onLoadStop: (_, __) {
                if (!mounted) return;
                setState(() {
                  _loaded = true;
                  _stage = '站点已加载，可以开始签到';
                });
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '用网页自己的登录态发请求（Cookie 自动带上），不读取、不保存 token。',
                style: t.textTheme.labelSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: (_busy || !_loaded) ? null : _run,
                  icon: _busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.play_arrow, size: 18),
                  label: Text(_busy ? '执行中…' : '开始签到'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}