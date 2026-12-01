import 'dart:convert';

import 'package:dio/dio.dart';

import '../core/errors.dart';

/// WorkBuddy 扫码登录（网关 `/v2/plugin/auth/*`）。
///
///   POST /v2/plugin/auth/state?platform=workbuddy → { state, authUrl }
///   GET  /v2/plugin/auth/token?state=...          → 11217 等待中 / 0|200 成功
///
/// 这不是网页 Cookie：拿到的是给 API 用的 accessToken，
/// 配合 uid / domain 就能调 billing 接口（签到、积分）。
class WorkBuddyOAuth {
  WorkBuddyOAuth(this.dio);

  final Dio dio;

  /// 主机名（不带 scheme）——凭据里的 domain 与 X-Domain 头都用这个形式。
  static const cnHost = 'www.codebuddy.cn';
  static const globalHost = 'www.workbuddy.ai';

  static const cnGateway = 'https://www.codebuddy.cn';
  static const globalGateway = 'https://www.workbuddy.ai';
  static const _platform = 'workbuddy';
  static const _ua = 'CLI/2.63.2 CodeBuddy/2.63.2';

  static String gateway({bool global = false}) =>
      global ? globalGateway : cnGateway;

  Map<String, String> _headers({String? bearer}) => {
        'Accept': 'application/json, text/plain, */*',
        'Content-Type': 'application/json',
        'X-Client-Platform': _platform,
        'User-Agent': _ua,
        if (bearer != null) 'Authorization': 'Bearer $bearer',
      };

  Future<({String state, String authUrl})> start({bool global = false}) async {
    final res = await dio.post<dynamic>(
      '${gateway(global: global)}/v2/plugin/auth/state?platform=$_platform',
      data: '{}',
      options: Options(
        headers: _headers(),
        responseType: ResponseType.json,
        validateStatus: (_) => true,
        receiveTimeout: const Duration(seconds: 20),
        sendTimeout: const Duration(seconds: 20),
      ),
    );
    final body = _asMap(res.data);
    if (res.statusCode != 200) throw NetworkError('网关返回 HTTP ${res.statusCode}');
    if (_code(body) != 0) {
      throw ParseFailed('发起登录失败：${body['msg'] ?? body['message'] ?? ''}');
    }
    final data = _asMap(body['data']);
    final state = data['state']?.toString() ?? '';
    final authUrl = data['authUrl']?.toString() ?? '';
    if (state.isEmpty || authUrl.isEmpty) {
      throw const ParseFailed('网关没有返回 state / authUrl');
    }
    return (state: state, authUrl: authUrl);
  }

  /// 轮询一次。返回 null 表示「还没扫码」。
  Future<WorkBuddyCredential?> poll(
    String state, {
    bool global = false,
  }) async {
    final res = await dio.get<dynamic>(
      '${gateway(global: global)}/v2/plugin/auth/token'
      '?state=${Uri.encodeQueryComponent(state)}',
      options: Options(
        headers: _headers(),
        responseType: ResponseType.json,
        validateStatus: (_) => true,
        receiveTimeout: const Duration(seconds: 20),
      ),
    );
    final body = _asMap(res.data);
    final code = _code(body);
    if (code == 11217) return null; // 等待扫码
    if (code != 0 && code != 200) {
      // 其它码一律当失败，避免把无效凭据存下来
      throw ParseFailed('登录失败：${body['msg'] ?? body['message'] ?? 'code $code'}');
    }

    // token 可能在顶层，也可能在 data / data.data
    final sources = [body, _asMap(body['data']), _asMap(_asMap(body['data'])['data'])];
    String? pick(List<String> keys) {
      for (final k in keys) {
        for (final s in sources) {
          final v = s[k];
          if (v is String && v.trim().isNotEmpty) return v.trim();
        }
      }
      return null;
    }

    final accessToken = pick(['access_token', 'accessToken']);
    if (accessToken == null) {
      throw const ParseFailed('登录成功但没有 access_token');
    }
    return WorkBuddyCredential(
      accessToken: accessToken,
      refreshToken: pick(['refresh_token', 'refreshToken']),
      uid: pick(['uid', 'uin', 'oneidAccountId']),
      enterpriseId: pick(['enterpriseId']),
      domain: WorkBuddyCredential.trustedDomain(pick(['domain']) ?? (global ? globalHost : cnHost)),
      nickname: pick(['nickname', 'nickName', 'name']),
    );
  }
}

class WorkBuddyCredential {
  const WorkBuddyCredential({
    required this.accessToken,
    this.refreshToken,
    this.uid,
    this.enterpriseId,
    required this.domain,
    this.nickname,
  });

  final String accessToken;
  final String? refreshToken;
  final String? uid;
  final String? enterpriseId;
  final String domain;
  final String? nickname;

  /// OAuth 响应、备份和 JWT 声明都不能任意指定 Bearer token 的接收方。
  static String trustedDomain(Object? value) {
    final host = (value ?? WorkBuddyOAuth.cnHost).toString().trim().toLowerCase();
    for (final known in const [WorkBuddyOAuth.cnHost, WorkBuddyOAuth.globalHost, 'www.codebuddy.ai']) {
      if (host == known || host == 'https://$known' || host == 'https://$known/') return known;
    }
    throw const AuthExpired('不支持的 WorkBuddy 网关，请重新扫码授权');
  }

  /// 存进 Keystore 的形态：JSON（token 可能不是 JWT，不能只存裸串）。
  String encode() => jsonEncode({
        'token': accessToken,
        if (refreshToken != null) 'refreshToken': refreshToken,
        if (uid != null) 'uid': uid,
        if (enterpriseId != null) 'enterpriseId': enterpriseId,
        'domain': domain,
        if (nickname != null) 'nickname': nickname,
      });

  Map<String, String> toMap() => {
        'token': accessToken,
        if (refreshToken != null) 'refreshToken': refreshToken!,
        if (uid != null) 'uid': uid!,
        if (enterpriseId != null) 'enterpriseId': enterpriseId!,
        'domain': domain,
        if (nickname != null) 'nickname': nickname!,
      };

  /// 解析 Keystore 里的 secret：兼容早期手填的裸 JWT。
  static WorkBuddyCredential parse(String secret) {
    final s = secret.trim();
    if (s.startsWith('{')) {
      try {
        final m = jsonDecode(s);
        if (m is Map) {
          final token = (m['token'] ?? m['access_token'] ?? '').toString();
          if (token.isNotEmpty) {
            return WorkBuddyCredential(
              accessToken: token,
              refreshToken: m['refreshToken']?.toString(),
              uid: m['uid']?.toString(),
              enterpriseId: m['enterpriseId']?.toString(),
              domain: trustedDomain(m['domain']),
              nickname: m['nickname']?.toString(),
            );
          }
        }
      } on FormatException {
        throw const AuthExpired('凭据格式异常，请重新扫码授权');
      }
      throw const AuthExpired('凭据里没有 token');
    }
    // 裸 JWT：从 payload 里取 sub / iss
    final parts = s.split('.');
    if (parts.length == 3) {
      try {
        final payload = jsonDecode(
          utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
        );
        if (payload is Map) {
          final iss = payload['iss']?.toString() ?? '';
          final host = Uri.tryParse(iss)?.host ?? '';
          return WorkBuddyCredential(
            accessToken: s,
            uid: payload['sub']?.toString(),
            domain: trustedDomain(host.isEmpty ? null : host),
          );
        }
      } on FormatException {
        throw const AuthExpired('凭据格式异常，请重新扫码授权');
      }
    }
    return WorkBuddyCredential(accessToken: s, domain: WorkBuddyOAuth.cnHost);
  }
}

Map<String, dynamic> _asMap(Object? v) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return v.map((k, val) => MapEntry(k.toString(), val));
  if (v is String && v.trim().startsWith('{')) {
    try {
      final m = jsonDecode(v);
      if (m is Map) return m.map((k, val) => MapEntry(k.toString(), val));
    } catch (_) {}
  }
  return {};
}

int? _code(Map<String, dynamic> body) {
  final v = body['code'] ?? body['error_code'];
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v);
  return null;
}
