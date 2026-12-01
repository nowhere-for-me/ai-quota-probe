import 'package:dio/dio.dart';

import '../core/errors.dart';
import '../core/models.dart';
import 'models.dart';
import 'platform.dart';
import 'workbuddy_oauth.dart';

/// WorkBuddy / CodeBuddy（腾讯）每日签到。
///
/// 协议（对齐桌面端 2.108.x）：
///   POST https://{host}/v2/billing/meter/checkin-activity-status  今日是否已签、连签天数
///   POST https://{host}/v2/billing/meter/daily-checkin             领取
/// 鉴权：Authorization Bearer <Keycloak JWT> + X-User-Id(JWT sub) + X-Domain(token 签发域名)。
/// 400 且 code 10001 / 文案含「已签到」→ 归 already，不算失败。
class WorkBuddyCheckin implements CheckinPlatform {
  @override
  String get provider => 'workbuddy';
  @override
  String get displayName => 'WorkBuddy';
  @override
  bool get verified => false;

  @override
  String get loginUrl => 'https://www.codebuddy.cn/';

  static const _cnHost = 'www.codebuddy.cn';
  static const _intlHost = 'www.codebuddy.ai';
  static const _ua = 'CLI/2.108.1 CodeBuddy/2.108.1';

  @override
  String? validateSecret(String secret) {
    final s = secret.trim();
    if (s.isEmpty) return '凭据为空';
    // 扫码登录存的是 JSON；也兼容早期手填的裸 JWT
    if (s.startsWith('{')) {
      try {
        final cred = WorkBuddyCredential.parse(s);
        return cred.accessToken.isEmpty ? '凭据里没有 accessToken' : null;
      } on ProviderError catch (e) {
        return e.userHint;
      }
    }
    final jwt = decodeJwt(s);
    if (jwt == null) return '不是有效的凭据，请用「扫码登录」重新授权';
    final exp = jwt['exp'];
    if (exp is num && exp * 1000 < DateTime.now().millisecondsSinceEpoch) {
      return '这个 token 已经过期了，请重新扫码登录';
    }
    return null;
  }

  /// token 签发域名决定国内版还是国际版。
  static String hostFor(String token) {
    final iss = decodeJwt(token)?['iss']?.toString() ?? '';
    final lower = iss.toLowerCase();
    if (lower.contains('codebuddy.ai') ||
        lower.contains('workbuddy.ai') ||
        lower.contains('workbuddy.cc')) {
      return _intlHost;
    }
    return _cnHost;
  }

  Map<String, String> _headers(WorkBuddyCredential cred) {
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ${cred.accessToken}',
      if (cred.uid != null) 'X-User-Id': cred.uid!,
      'X-Domain': cred.domain,
      'X-Product': 'SaaS',
      'User-Agent': _ua,
    };
  }

  @override
  Future<CheckinResult> run(
    Dio dio,
    Account account,
    String secret, {
    bool Function()? isCancelled,
  }) async {
    try {
      final cred = WorkBuddyCredential.parse(secret);
      final headers = _headers(cred);
      final base = 'https://${cred.domain}';
      // 1) 先探：今日已签就不发领取请求
      final st = await postJson(
        dio,
        '$base/v2/billing/meter/checkin-activity-status',
        headers: headers,
        isCancelled: isCancelled,
      );
      if (bizCode(st) == 1001) throw const AuthExpired();
      final sd = st['data'];
      if (httpStatus(st) != 200 || bizCode(st) != 0 || sd is! Map) {
        return const CheckinResult(CheckinStatus.failed, message: '未能确认今日签到状态，未发送领取请求');
      }
      final checked = sd['today_checked_in'] ?? sd['checked_in'];
      if (checked is! bool) {
        return const CheckinResult(CheckinStatus.failed, message: '签到状态未知，未发送领取请求');
      }
      final streak = int.tryParse('${sd['streak_days']}') ?? 0;
      final dailyCredit = double.tryParse('${sd['daily_credit']}');

      if (checked) {
        return CheckinResult(
          CheckinStatus.already,
          message: '今日已签（连签 $streak 天）',
        );
      }

      // 2) 领取
      final r = await postJson(
        dio,
        '$base/v2/billing/meter/daily-checkin',
        headers: headers,
        isCancelled: isCancelled,
      );
      final status = httpStatus(r);
      final code = bizCode(r);
      final msg = bizMessage(r);

      if (status >= 200 && status < 300 && (code == 0 || code == null)) {
        final d = (r['data'] as Map?)?.cast<String, dynamic>() ?? const {};
        final amount = (d['credit'] ?? d['today_credit'] ?? d['daily_credit'] ??
                dailyCredit) as num?;
        return CheckinResult(
          CheckinStatus.ok,
          gain: amount?.toDouble(),
          message: '签到成功${streak > 0 ? '（连签 ${streak + 1} 天）' : ''}',
        );
      }
      if ((status == 400 || code != 0) &&
          (code == 10001 || isAlreadyMessage(msg))) {
        return const CheckinResult(CheckinStatus.already, message: '今日已签');
      }
      if (status == 404) {
        return CheckinResult(
          CheckinStatus.skipped,
          message: '${cred.domain} 暂无签到活动（404）',
        );
      }
      return CheckinResult(
        CheckinStatus.failed,
        message: '签到失败：HTTP $status，业务码 ${code ?? '未知'}',
      );
    } on ProviderError catch (e) {
      return CheckinResult(
        e is AuthExpired ? CheckinStatus.expired : CheckinStatus.failed,
        message: e.userHint,
      );
    }
  }
}