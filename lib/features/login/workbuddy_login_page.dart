import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../checkin/workbuddy_oauth.dart';

/// WorkBuddy 扫码登录：先向网关要 state + authUrl，在 App 内打开登录页，
/// 同时轮询 `auth/token`。用户在页面里登录成功后，轮询会拿到 accessToken。
class WorkBuddyLoginPage extends StatefulWidget {
  const WorkBuddyLoginPage({super.key, this.global = false});

  final bool global;

  @override
  State<WorkBuddyLoginPage> createState() => _WorkBuddyLoginPageState();
}

class _WorkBuddyLoginPageState extends State<WorkBuddyLoginPage> {
  final _dio = Dio();
  late final WorkBuddyOAuth _oauth = WorkBuddyOAuth(_dio);

  Timer? _timer;
  String? _authUrl;
  String? _state;
  String? _error;
  String _stage = '正在获取登录地址…';
  int _polls = 0;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      final r = await _oauth.start(global: widget.global);
      if (!mounted) return;
      setState(() {
        _state = r.state;
        _authUrl = r.authUrl;
        _stage = '请在下方登录（扫码或手机号）';
      });
      _timer = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _stage = '获取登录地址失败';
        _error = '请检查网络后重新打开。';
      });
    }
  }

  Future<void> _poll() async {
    final state = _state;
    if (state == null) return;
    if (_polls++ > 150) {
      _timer?.cancel();
      if (mounted) setState(() => _stage = '登录超时，请重新打开');
      return;
    }
    try {
      final cred = await _oauth.poll(state, global: widget.global);
      if (cred == null) {
        if (mounted) {
          setState(() => _stage = '等待登录中…（已轮询 $_polls 次）');
        }
        return;
      }
      _timer?.cancel();
      if (!mounted) return;
      Navigator.of(context).pop(cred);
    } catch (_) {
      // Transport exceptions can include the login URL or state value.
      if (mounted) setState(() => _error = '暂未取得登录状态，稍后自动重试。');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('WorkBuddy 登录')),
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
                      style: t.textTheme.labelSmall
                          ?.copyWith(color: t.colorScheme.error)),
                ],
              ],
            ),
          ),
          Expanded(
            child: _authUrl == null
                ? const Center(child: CircularProgressIndicator())
                : InAppWebView(
                    initialUrlRequest: URLRequest(url: WebUri(_authUrl!)),
                  ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Text(
            '登录成功后自动返回。凭据在本机加密保存，用于向 WorkBuddy 认证。',
            style: t.textTheme.labelSmall,
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}