/// 从网页登录后的 localStorage / Cookie 里识别凭据。
///
/// 纯逻辑，不依赖 WebView，便于单测——WebView 里的行为没法在测试里跑。
library;

/// JWT 形状：三段 base64url。
final _jwtRe = RegExp(r'[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{6,}');

/// 设备号候选的键名（各平台叫法不同）。
final _deviceKeyRe = RegExp(r'device[_-]?id|machine[_-]?id|deviceid|mid|did$',
    caseSensitive: false);

/// 刷新令牌的键名。
final _refreshKeyRe = RegExp(r'refresh[_-]?token|refreshtoken',
    caseSensitive: false);

/// 解析 `document.cookie` 字符串为键值对。
Map<String, String> parseCookies(String raw) {
  final out = <String, String>{};
  for (final part in raw.split(';')) {
    final t = part.trim();
    if (t.isEmpty) continue;
    final i = t.indexOf('=');
    if (i <= 0) continue;
    out[t.substring(0, i).trim()] = t.substring(i + 1).trim();
  }
  return out;
}

/// 从任意文本里抽出所有 JWT 候选（按出现顺序去重）。
List<String> findJwts(String text) {
  final seen = <String>{};
  final out = <String>[];
  for (final m in _jwtRe.allMatches(text)) {
    final v = m.group(0)!;
    if (seen.add(v)) out.add(v);
  }
  return out;
}

class CapturedCredential {
  const CapturedCredential({
    required this.token,
    this.refreshToken,
    this.deviceId,
    required this.from,
  });

  final String token;
  final String? refreshToken;
  final String? deviceId;

  /// 来源描述，如 `localStorage.access_token` / `Cookie.token`，便于用户判断。
  final String from;

  @override
  String toString() => '${_short(token)} ← $from';
}

String _short(String s) =>
    s.length <= 18 ? s : '${s.substring(0, 10)}…${s.substring(s.length - 6)}';

/// 分析一次抓取结果。
///
/// [storage] 是 localStorage 的键值，[cookieHeader] 是 document.cookie。
/// 返回按「键名像 token」优先排序的候选列表，最多 10 条。
({List<CapturedCredential> credentials, String? deviceId}) analyzeCapture({
  required Map<String, String> storage,
  required String cookieHeader,
}) {
  final found = <CapturedCredential>[];
  final cookies = parseCookies(cookieHeader);
  final merged = <String, String>{...cookies, ...storage};

  /// 键可能带来源前缀（`sessionStorage.xxx`），来源标签要如实反映。
  final storageKeys = storage.keys.toSet();
  String sourceOf(String key) {
    if (key.startsWith('localStorage.')) return key;
    if (key.startsWith('sessionStorage.')) return key;
    if (storageKeys.contains(key)) return 'localStorage.$key';
    return 'Cookie.$key';
  }

  // 设备号：优先取键名匹配且值是数字/短串的
  String? deviceId;
  for (final e in merged.entries) {
    if (!_deviceKeyRe.hasMatch(e.key)) continue;
    final v = e.value.trim().replaceAll('"', '');
    if (v.isEmpty) continue;
    final cur = deviceId;
    if (cur == null || v.length < cur.length) {
      deviceId = v;
    }
  }

  String? refresh;
  // 1) 独立的 refreshToken 键
  for (final e in merged.entries) {
    if (_refreshKeyRe.hasMatch(e.key) && e.value.isNotEmpty) {
      refresh = e.value.trim().replaceAll('"', '');
      break;
    }
  }
  // 2) 有的平台把整个 token 对象塞进一个键，refresh_token 在 JSON 值里
  if (refresh == null) {
    final re = RegExp(r'"refresh[_-]?token"\s*:\s*"([^"]+)"',
        caseSensitive: false);
    for (final v in merged.values) {
      final m = re.firstMatch(v);
      if (m != null) {
        refresh = m.group(1);
        break;
      }
    }
  }

  void add(String source, String value) {
    for (final t in findJwts(value)) {
      found.add(CapturedCredential(
        token: t,
        refreshToken: refresh,
        deviceId: deviceId,
        from: source,
      ));
    }
  }

  // 1) 键名里带 token 的，最先
  for (final e in merged.entries) {
    if (RegExp(r'token|auth|jwt|bearer', caseSensitive: false)
        .hasMatch(e.key)) {
      add(sourceOf(e.key), e.value);
    }
  }
  // 2) 其余字段里藏着的（有的平台把 JSON 整串塞一个键）
  for (final e in merged.entries) {
    if (e.value.length < 40) continue;
    add(sourceOf(e.key), e.value);
  }

  // 去重 + 截断
  final seen = <String>{};
  final uniq = <CapturedCredential>[];
  for (final c in found) {
    if (seen.add(c.token)) uniq.add(c);
  }
  return (
    credentials: uniq.take(10).toList(),
    deviceId: deviceId,
  );
}
