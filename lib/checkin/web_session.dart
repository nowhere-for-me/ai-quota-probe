/// 「网页会话内签到」：不提取 token，直接用 WebView 里的登录态发请求。
///
/// 为什么需要这条路：部分平台（WorkBuddy）的网页凭据是 HttpOnly Cookie，
/// JavaScript 与 CookieManager 都读不到，只能借浏览器会话本身去发同源请求。
/// 前提是 WebView 的 Cookie 会持久化——登录一次后，后续请求都带着。
library;

import 'dart:convert';

class WebCheckinConfig {
  const WebCheckinConfig({
    required this.provider,
    required this.origin,
    required this.statusPath,
    required this.claimPath,
  });

  final String provider;

  /// 需要先加载的站点根地址（为了拿到同源上下文）。
  final String origin;
  final String statusPath;
  final String claimPath;
}

/// 已知支持「网页会话签到」的平台。
///
/// Trae 不在这里：它的签到接口在 `api.trae.cn`，与网页 `www.trae.cn` 不同源，
/// 浏览器会以 CORS 拒绝携带 Cookie 的请求。
const webCheckinConfigs = <String, WebCheckinConfig>{
  'workbuddy': WebCheckinConfig(
    provider: 'workbuddy',
    origin: 'https://www.codebuddy.cn',
    statusPath: '/v2/billing/meter/checkin-activity-status',
    claimPath: '/v2/billing/meter/daily-checkin',
  ),
};

/// 生成一个执行同源 POST 并回传状态码与响应体的 JS。
///
/// 业务判断留在 Dart 侧，JS 只负责发请求——出问题时好排查。
String buildFetchScript(String path) => '''
(async () => {
  try {
    const r = await fetch('$path', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
      body: '{}',
      credentials: 'include',
      cache: 'no-store'
    });
    const text = await r.text();
    return JSON.stringify({ ok: true, status: r.status, body: text });
  } catch (e) {
    return JSON.stringify({ ok: false, error: String(e) });
  }
})()
''';

class WebFetchResult {
  const WebFetchResult({required this.status, required this.body, this.error});

  final int status;
  final Map<String, dynamic> body;
  final String? error;

  bool get ok => error == null;
}

/// 解析 JS 回传的 `{ok, status, body}`。
WebFetchResult parseFetchResult(String raw) {
  Object? outer;
  try {
    outer = jsonDecode(raw);
  } catch (_) {
    return const WebFetchResult(status: 0, body: {}, error: '返回值不是 JSON');
  }
  if (outer is! Map) {
    return const WebFetchResult(status: 0, body: {}, error: '返回格式异常');
  }
  if (outer['ok'] != true) {
    return WebFetchResult(
      status: 0,
      body: const {},
      error: '${outer['error'] ?? '请求失败'}',
    );
  }
  final status = (outer['status'] as num?)?.toInt() ?? 0;
  final bodyText = outer['body']?.toString() ?? '';
  if (bodyText.trim().isEmpty) {
    return WebFetchResult(status: status, body: const {});
  }
  try {
    final decoded = jsonDecode(bodyText);
    return WebFetchResult(
      status: status,
      body: decoded is Map ? Map<String, dynamic>.from(decoded) : const {},
    );
  } catch (_) {
    return WebFetchResult(
      status: status,
      body: const {},
      error: '响应不是 JSON（HTTP $status）',
    );
  }
}

/// 依据 status / claim 的返回，判断该继续领还是已经领过。
enum WebCheckinDecision { already, needClaim, failed, noActivity, expired }

WebCheckinDecision decideFromStatus(WebFetchResult r) {
  if (!r.ok) return WebCheckinDecision.failed;
  if (r.status == 401 || r.status == 403) return WebCheckinDecision.expired;
  if (r.status == 404) return WebCheckinDecision.noActivity;
  final code = (r.body['code'] ?? r.body['error_code']);
  if (code is num && code != 0) return WebCheckinDecision.failed;
  final data = r.body['data'];
  if (data is Map) {
    if (data['today_checked_in'] == true || data['checked_in'] == true) {
      return WebCheckinDecision.already;
    }
  }
  return WebCheckinDecision.needClaim;
}

/// claim 返回是否算成功，以及能拿到多少积分。
({bool ok, bool already, double? gain, String? message}) readClaim(
  WebFetchResult r,
) {
  if (!r.ok) return (ok: false, already: false, gain: null, message: r.error);
  if (r.status == 401 || r.status == 403) {
    return (ok: false, already: false, gain: null, message: '登录已过期');
  }
  final code = r.body['code'] ?? r.body['error_code'];
  final msg = (r.body['msg'] ?? r.body['message'] ?? '').toString();
  final isAlready = RegExp(r'已签到|签到过|重复|already', caseSensitive: false)
      .hasMatch(msg);

  if (r.status >= 200 && r.status < 300 && (code == null || code == 0)) {
    final data = r.body['data'];
    double? gain;
    if (data is Map) {
      final v = data['credit'] ?? data['today_credit'] ?? data['daily_credit'];
      if (v is num) gain = v.toDouble();
    }
    return (ok: true, already: false, gain: gain, message: '签到成功');
  }
  if (isAlready || code == 10001) {
    return (ok: false, already: true, gain: null, message: '今天已签到');
  }
  return (
    ok: false,
    already: false,
    gain: null,
    message: '签到失败：HTTP ${r.status}${msg.isEmpty ? '' : ' $msg'}'
  );
}