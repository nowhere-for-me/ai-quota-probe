import 'package:dio/dio.dart';

import '../core/errors.dart';
import '../core/models.dart';
import 'models.dart';
import 'platform.dart';

/// Trae（字节）每日积分签到。
///
/// 协议：
///   POST https://api.trae.cn/trae/api/v2/ug/checkin_credits/status  {}  是否已签 / 预告额度
///   POST https://api.trae.cn/trae/api/v2/ug/checkin_credits/claim   {}  领取
///
/// 两个坑（社区实测，非猜测）：
///   1. `x-device-id` 必须是**纯数字**设备号，传 GUID 会被服务端回 `code 9074`；
///   2. 同一设备号服务端「每日限一领」，多账号必须各自独立设备号，
///      所以设备号按 uid 确定性派生（同账号每次一致，不同账号不同）。
///
/// 鉴权：`authorization: Cloud-IDE-JWT <jwt>`，且必须带全套 IDE 请求头。
class TraeCheckin implements CheckinPlatform {
  @override
  String get provider => 'trae';
  @override
  String get displayName => 'Trae';
  @override
  bool get verified => false;

  @override
  String get loginUrl => 'https://www.trae.cn/';

  static const _api = 'https://api.trae.cn';
  static const _statusUrl = '$_api/trae/api/v2/ug/checkin_credits/status';
  static const _claimUrl = '$_api/trae/api/v2/ug/checkin_credits/claim';

  @override
  String? validateSecret(String secret) {
    final jwt = decodeJwt(secret.trim());
    if (jwt == null) return '不是 Trae 的 Cloud-IDE-JWT';
    final exp = jwt['exp'];
    if (exp is num && exp * 1000 < DateTime.now().millisecondsSinceEpoch) {
      return '这个 Trae token 已经过期，请重新登录';
    }
    if (_uid(jwt) == null) return 'token 里缺少用户 id';
    return null;
  }

  static String? _uid(Map<String, dynamic> jwt) {
    final data = jwt['data'];
    if (data is Map && data['id'] != null) return '${data['id']}';
    return jwt['sub']?.toString();
  }

  /// 设备指纹：attempt=0 用默认号，>0 时换一组（9074 重试用）。
  ({String deviceId, String marketUserId, String sessionId}) deviceFor(
    String uid, [
    int attempt = 0,
  ]) {
    final digits =
        seededBytes(uid, 'devid:$attempt', 15).map((b) => '${48 + (b % 10)}');
    return (
      deviceId: digits.join(),
      marketUserId: seededUuid(uid, 'market:$attempt'),
      sessionId: _hexAll(seededBytes(uid, 'sess', 32)),
    );
  }

  static String _hexAll(List<int> b) =>
      b.map((x) => x.toString().padLeft(2, '0')).join();

  Map<String, String> _headers(String jwt, int attempt) {
    final payload = decodeJwt(jwt);
    final uid = (payload == null ? null : _uid(payload)) ?? 'anonymous';
    final dev = deviceFor(uid, attempt);
    return {
      'accept': '*/*',
      'accept-language': 'zh-CN',
      'authorization': 'Cloud-IDE-JWT ${jwt.trim()}',
      'content-type': 'application/json',
      'user-agent': 'VSCode 1.107.1 (TRAE SOLO CN)',
      'x-market-client-id': 'VSCode 1.107.1',
      'x-market-user-id': dev.marketUserId,
      'x-user-region': 'CN',
      'x-device-id': dev.deviceId,
      'x-lgw-req-sdk-type': '3',
      'package-type': 'stable_cn',
      'x-request-id': randomHex(16),
      'x-lscbd-aid': '787976',
      'x-lscbd-platform': 'android',
      'app-version': '0.1.45',
      'x-tt-trace-id': '00-${randomHex(8)}-01',
      'vscode-sessionid': dev.sessionId,
    };
  }

  @override
  Future<CheckinResult> run(
    Dio dio,
    Account account,
    String secret, {
    bool Function()? isCancelled,
  }) async {
    final jwt = secret.trim();
    try {
      // 1) 先探
      final st = await postJson(
        dio,
        _statusUrl,
        headers: _headers(jwt, 0),
        isCancelled: isCancelled,
      );
      final stCode = bizCode(st);
      if (stCode == 1001) throw const AuthExpired();
      if (stCode == 9074) {
        return await _claimWithRetry(dio, jwt, isCancelled);
      }
      if (stCode != 0) {
        final msg = bizMessage(st);
        if (isAlreadyMessage(msg)) {
          return const CheckinResult(CheckinStatus.already, message: '今天已签到');
        }
        return CheckinResult(
          CheckinStatus.failed,
          message: '状态查询失败：$msg${stCode == null ? '' : '（code $stCode）'}',
        );
      }
      final checked = findField(st, 'checked_in');
      if (checked == true || checked == 1) {
        return const CheckinResult(CheckinStatus.already, message: '今天已签到');
      }
      final expected =
          (findField(st, 'credits') as num?)?.toDouble() ?? 150.0;
      return await _claimWithRetry(dio, jwt, isCancelled, expected: expected);
    } on ProviderError catch (e) {
      return CheckinResult(
        e is AuthExpired ? CheckinStatus.expired : CheckinStatus.failed,
        message: e.userHint,
      );
    }
  }

  /// claim；遇到 9074 换一组派生设备号重试一次（服务端会拒陌生设备号）。
  Future<CheckinResult> _claimWithRetry(
    Dio dio,
    String jwt,
    bool Function()? isCancelled, {
    double expected = 150,
  }) async {
    for (var attempt = 0; attempt <= 1; attempt++) {
      if (isCancelled?.call() ?? false) {
        return const CheckinResult(CheckinStatus.cancelled);
      }
      try {
        final r = await postJson(
          dio,
          _claimUrl,
          headers: _headers(jwt, attempt),
          isCancelled: isCancelled,
        );
        final code = bizCode(r);
        final msg = bizMessage(r);
        if (code == 1001) {
          return const CheckinResult(CheckinStatus.expired);
        }
        if (code == 9074 && attempt == 0) {
          await Future<void>.delayed(const Duration(seconds: 3));
          continue;
        }
        if (code == 0) {
          final claimed = (findField(r, 'credits') as num?)?.toDouble() ?? expected;
          return CheckinResult(
            CheckinStatus.ok,
            gain: claimed,
            message: '签到成功，+${claimed.toStringAsFixed(0)} 积分',
          );
        }
        if (isAlreadyMessage(msg)) {
          return const CheckinResult(CheckinStatus.already, message: '今天已签到');
        }
        return CheckinResult(
          CheckinStatus.failed,
          message: '领取失败：$msg${code == null ? '' : '（code $code）'}',
        );
      } on ProviderError catch (e) {
        if (e is AuthExpired) return const CheckinResult(CheckinStatus.expired);
        if (attempt == 1) {
          return CheckinResult(CheckinStatus.failed, message: e.userHint);
        }
      }
    }
    return const CheckinResult(
      CheckinStatus.failed,
      message: '设备号被拒（code 9074），换号重试仍失败',
    );
  }
}