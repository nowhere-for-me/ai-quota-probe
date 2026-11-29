/// 签到任务的步骤模型。
library;

enum CheckinStatus {
  /// 领取成功
  ok,

  /// 今天已经领过（先探后领命中）
  already,

  /// 主动跳过（未开启活动等）
  skipped,

  /// 遇到验证码，需要人工
  captcha,

  /// 登录过期
  expired,

  /// 被平台拦截
  blocked,

  /// 被取消
  cancelled,

  /// 其他失败
  failed,
}

extension CheckinStatusX on CheckinStatus {
  String get label => switch (this) {
        CheckinStatus.ok => '已领取',
        CheckinStatus.already => '今天领过了',
        CheckinStatus.skipped => '已跳过',
        CheckinStatus.captcha => '需要验证',
        CheckinStatus.expired => '登录过期',
        CheckinStatus.blocked => '被拦截',
        CheckinStatus.cancelled => '已取消',
        CheckinStatus.failed => '失败',
      };
}

class CheckinResult {
  const CheckinResult(this.status, {this.gain, this.message});

  final CheckinStatus status;
  final double? gain;
  final String? message;

  @override
  String toString() => '${status.name}${gain != null ? ' +$gain' : ''}';
}

/// 断言：读 jsonPath，与期望值比较。
class Expect {
  const Expect(this.jsonPath, {this.eq, this.contains});

  final String jsonPath;
  final Object? eq;
  final String? contains;

  bool matches(Object? actual) {
    if (eq != null) return actual == eq;
    if (contains != null) {
      return actual?.toString().contains(contains!) ?? false;
    }
    return actual != null;
  }
}

/// 一个步骤。只支持 get/post —— 「点一下领取」够用了。
class CheckinStep {
  const CheckinStep({
    required this.op,
    required this.path,
    this.headers = const {},
    this.body,
    this.expect,
    this.save,
    this.onTrue,
  });

  final String op; // get | post
  final String path;
  final Map<String, String> headers;
  final Map<String, Object?>? body;
  final Expect? expect;

  /// 命中后把值存进结果，如 {'gain': '$.data.credits'}
  final Map<String, String>? save;

  /// expect 成立时的结论：already / skipped
  final CheckinStatus? onTrue;
}

class CheckinTask {
  const CheckinTask({
    required this.id,
    required this.platform,
    required this.baseUrl,
    required this.steps,
  });

  final String id;
  final String platform;
  final String baseUrl;
  final List<CheckinStep> steps;
}