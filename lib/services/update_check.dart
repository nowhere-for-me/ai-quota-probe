import 'package:dio/dio.dart';

/// 一条发布信息（从 GitHub Releases 读）。
class ReleaseInfo {
  const ReleaseInfo({
    required this.tag,
    required this.name,
    required this.body,
    required this.pageUrl,
    this.apkUrl,
  });

  final String tag;
  final String name;
  final String body;
  final String pageUrl;
  final String? apkUrl;

  String get version => tag.startsWith('v') ? tag.substring(1) : tag;
}

/// 拉最新 Release。失败返回 null，不打扰用户。
Future<ReleaseInfo?> fetchLatestRelease(
  Dio dio, {
  String owner = 'nowhere-for-me',
  String repo = 'ai-quota-probe',
}) async {
  try {
    final res = await dio.get<dynamic>(
      'https://api.github.com/repos/$owner/$repo/releases/latest',
      options: Options(
        headers: {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'juhe-app',
        },
        responseType: ResponseType.json,
        validateStatus: (_) => true,
        receiveTimeout: const Duration(seconds: 12),
      ),
    );
    if (res.statusCode != 200 || res.data is! Map) return null;
    final m = Map<String, dynamic>.from(res.data as Map);
    final tag = (m['tag_name'] ?? '').toString();
    if (tag.isEmpty) return null;
    String? apk;
    final assets = m['assets'];
    if (assets is List) {
      for (final a in assets) {
        if (a is Map && '${a['name']}'.endsWith('.apk')) {
          apk = a['browser_download_url']?.toString();
          break;
        }
      }
    }
    return ReleaseInfo(
      tag: tag,
      name: (m['name'] ?? tag).toString(),
      body: (m['body'] ?? '').toString(),
      pageUrl: (m['html_url'] ?? '').toString(),
      apkUrl: apk,
    );
  } catch (_) {
    return null;
  }
}

/// 版本比较：返回 true 表示 [remote] 比 [local] 新。
///
/// 只比 `x.y.z`，忽略后缀；无法解析时保守返回 false（不提示更新）。
bool isNewer(String remote, String local) {
  List<int>? parse(String v) {
    final core = v.split('-').first.split('+').first;
    final parts = core.split('.');
    if (parts.length < 2) return null;
    final out = <int>[];
    for (final p in parts) {
      final n = int.tryParse(p);
      if (n == null) return null;
      out.add(n);
    }
    return out;
  }

  final r = parse(remote);
  final l = parse(local);
  if (r == null || l == null) return false;
  final n = r.length > l.length ? r.length : l.length;
  for (var i = 0; i < n; i++) {
    final a = i < r.length ? r[i] : 0;
    final b = i < l.length ? l[i] : 0;
    if (a != b) return a > b;
  }
  return false;
}
