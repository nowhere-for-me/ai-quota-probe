import 'package:dio/dio.dart';

import '../core/errors.dart';
import '../core/models.dart';
import 'models.dart';
import 'platform.dart';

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
    final jwt = decodeJwt(secret.trim());
    if (jwt == null) return '不是有效的 JWT，请从 WorkBuddy 客户端重新导入';
    final exp = jwt['exp'];
    if (exp is num && exp * 1000 < DateTime.now().millisecondsSinceEpoch) {
      return '这个 token 已经过期了，请重新登录后再导入';
    }
    if (jwt['sub'] == null) return 'token 里缺少用户 id';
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

  Map<String, String> _headers(String token, String host) {
    final sub = decodeJwt(token)?['sub']?.toString() ?? '';
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
      'X-User-Id': sub,
      'X-Domain': host,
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
    final token = secret.trim();
    final host = hostFor(token);
    final headers = _headers(token, host);
    final base = 'https://$host';

    try {
      // 1) 先探：今日已签就不发领取请求
      final st = await postJson(
        dio,
        '$base/v2/billing/meter/checkin-activity-status',
        headers: headers,
        isCancelled: isCancelled,
      );
      if (httpStatus(st) == 401) throw const AuthExpired();
      final sd = (httpStatus(st) == 200 && bizCode(st) == 0)
          ? (st['data'] as Map?)?.cast<String, dynamic>()
          : null;
      final streak = (sd?['streak_days'] as num?)?.toInt() ?? 0;
      final dailyCredit = (sd?['daily_credit'] as num?)?.toDouble();

      if (sd != null &&
          (sd['today_checked_in'] == true || sd['checked_in'] == true)) {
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
          message: '$host 暂无签到活动（404）',
        );
      }
      return CheckinResult(
        CheckinStatus.failed,
        message: '签到失败：HTTP $status${msg.isEmpty ? '' : ' $msg'}',
      );
    } on ProviderError catch (e) {
      return CheckinResult(
        e is AuthExpired ? CheckinStatus.expired : CheckinStatus.failed,
        message: e.userHint,
      );
    }
  }
}