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
    this.usagePath,
  });

  final String provider;

  /// 需要先加载的站点根地址（为了拿到同源上下文）。
  final String origin;
  /// 可以是同源路径，也可以是跨域的绝对 URL（Trae 就是后者）。
  final String statusPath;
  final String claimPath;

  /// 可选：积分接口，用于在签到同时把积分读出来。
  final String? usagePath;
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
  // Trae 的接口在 api.trae.cn，与网页不同源；实测 CORS 放行带 Cookie 的请求，
  // 所以这里直接写绝对 URL。
  'trae': WebCheckinConfig(
    provider: 'trae',
    origin: 'https://www.trae.cn',
    statusPath: 'https://api.trae.cn/trae/api/v2/ug/checkin_credits/status',
    claimPath: 'https://api.trae.cn/trae/api/v2/ug/checkin_credits/claim',
    usagePath: 'https://api.trae.cn/trae/api/v2/pay/ide_user_ent_usage',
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
  // 1001 = 未认证（两个平台的约定一致）
  if (code is num && code == 1001) return WebCheckinDecision.expired;
  if (code is num && code != 0) return WebCheckinDecision.failed;
  // WorkBuddy: data.today_checked_in / data.checked_in
  // Trae: 顶层 checked_in
  for (final holder in [r.body, r.body['data']]) {
    if (holder is Map &&
        (holder['today_checked_in'] == true || holder['checked_in'] == true)) {
      return WebCheckinDecision.already;
    }
  }
  return WebCheckinDecision.needClaim;
}

/// 从积分接口的返回里读「剩余 / 总量」。两个平台的字段路径不同，这里都试一遍。
({double? remaining, double? total}) readCredits(WebFetchResult r) {
  if (!r.ok) return (remaining: null, total: null);
  final body = r.body;
  // WorkBuddy: data.Response.Data.Accounts[]
  final accounts = _deep(body, ['data', 'Response', 'Data', 'Accounts']);
  if (accounts is List) {
    double rem = 0, total = 0;
    for (final a in accounts) {
      if (a is! Map) continue;
      double n(String k1, String k2) =>
          _num(a[k1]) ?? _num(a[k2]) ?? 0;
      rem += n('CapacityRemainPrecise', 'CapacityRemain') +
          n('CycleCapacityRemainPrecise', 'CycleCapacityRemain');
      total += n('CapacitySizePrecise', 'CapacitySize') +
          n('CycleCapacitySizePrecise', 'CycleCapacitySize');
    }
    return (remaining: rem, total: total == 0 ? null : total);
  }
  // Trae: usage_summary {total_amount, consumed_amount}
  final summary = body['usage_summary'];
  if (summary is Map) {
    final total = _num(summary['total_amount']);
    final used = _num(summary['consumed_amount']) ?? 0;
    if (total != null) return (remaining: total - used, total: total);
  }
  // Trae: user_entitlement_pack_list
  final packs = body['user_entitlement_pack_list'];
  if (packs is List) {
    double total = 0, used = 0;
    for (final p in packs) {
      if (p is! Map) continue;
      final base = p['entitlement_base_info'];
      final limit = base is Map ? _num(base['quota']?['credits_limit']) : null;
      if (limit == null) continue;
      total += limit;
      used += _num(p['usage']?['credits_amount']) ?? 0;
    }
    return (remaining: total - used, total: total == 0 ? null : total);
  }
  return (remaining: null, total: null);
}

double? _num(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

Object? _deep(Object? root, List<String> path) {
  Object? cur = root;
  for (final k in path) {
    if (cur is! Map) return null;
    cur = cur[k];
  }
  return cur;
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
  final isAlready = RegExp(r'已签到|签到过|重复|already|checked_in', caseSensitive: false)
      .hasMatch(msg);
  if (code is num && code == 9074) {
    return (ok: false, already: false, gain: null, message: '设备号被拒（9074），请用网页再试一次');
  }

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