/// 统一数据模型。字段与 03-数据与存储.md 的表结构一一对应。
library;

enum AuthKind { apiKey, session, relay }

enum WindowKind { money, credits, quota, tokens }

enum QuotaSource { api, session, relay, estimated }

enum Confidence { exact, estimated }

/// 快照状态：ok 正常；stale 是旧值（本次刷新失败）；unknown 从未取到过。
enum WindowStatus { ok, stale, unknown }

AuthKind authKindFrom(String v) => switch (v) {
      'session' => AuthKind.session,
      'relay' => AuthKind.relay,
      _ => AuthKind.apiKey,
    };

String authKindName(AuthKind v) => switch (v) {
      AuthKind.session => 'session',
      AuthKind.relay => 'relay',
      AuthKind.apiKey => 'api_key',
    };

/// 一个平台账号。
class Account {
  const Account({
    required this.id,
    required this.platform,
    required this.label,
    required this.authKind,
    required this.secretRef,
    this.baseUrl,
    this.region,
    this.quotaPerUnit,
    this.enabled = true,
    this.sortIndex = 0,
    this.lastOkAt,
    this.status = 'unknown',
  });

  final String id;
  final String platform;
  final String label;
  final AuthKind authKind;

  /// Keystore 里的键名，**数据库里不存明文凭据**。
  final String secretRef;
  final String? baseUrl;
  final String? region;

  /// 仅中转站使用：多少 quota 记作 1 美元（new-api 默认 500000）。
  final double? quotaPerUnit;
  final bool enabled;
  final int sortIndex;
  final int? lastOkAt;

  /// ok | expired | blocked | unknown
  final String status;

  Account copyWith({bool? enabled, int? lastOkAt, String? status, String? label}) =>
      Account(
        id: id,
        platform: platform,
        label: label ?? this.label,
        authKind: authKind,
        secretRef: secretRef,
        baseUrl: baseUrl,
        region: region,
        quotaPerUnit: quotaPerUnit,
        enabled: enabled ?? this.enabled,
        sortIndex: sortIndex,
        lastOkAt: lastOkAt ?? this.lastOkAt,
        status: status ?? this.status,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'platform': platform,
        'label': label,
        'auth_kind': authKindName(authKind),
        'base_url': baseUrl,
        'region': region,
        'quota_per_unit': quotaPerUnit,
        'secret_ref': secretRef,
        'enabled': enabled ? 1 : 0,
        'sort_index': sortIndex,
        'last_ok_at': lastOkAt,
        'status': status,
      };

  static Account fromMap(Map<String, Object?> m) => Account(
        id: m['id'] as String,
        platform: m['platform'] as String,
        label: m['label'] as String,
        authKind: authKindFrom(m['auth_kind'] as String),
        secretRef: m['secret_ref'] as String,
        baseUrl: m['base_url'] as String?,
        region: m['region'] as String?,
        quotaPerUnit: (m['quota_per_unit'] as num?)?.toDouble(),
        enabled: (m['enabled'] as int? ?? 1) == 1,
        sortIndex: m['sort_index'] as int? ?? 0,
        lastOkAt: m['last_ok_at'] as int?,
        status: m['status'] as String? ?? 'unknown',
      );
}

/// 一个额度窗口：余额、积分、配额都套这个结构。
class QuotaWindow {
  const QuotaWindow({
    required this.id,
    required this.accountId,
    required this.metric,
    required this.kind,
    required this.unit,
    required this.window,
    this.limitValue,
    this.used,
    this.remaining,
    this.resetAt,
    this.source = QuotaSource.api,
    this.confidence = Confidence.exact,
    this.status = WindowStatus.unknown,
  });

  final String id;
  final String accountId;

  /// 指标名，如 balance / weekly / five_hour
  final String metric;
  final WindowKind kind;

  /// CNY / USD / credits / 次 / tokens
  final String unit;

  /// balance | 5h | weekly | monthly | cycle
  final String window;
  final double? limitValue;
  final double? used;
  final double? remaining;
  final int? resetAt;
  final QuotaSource source;
  final Confidence confidence;
  final WindowStatus status;

  /// 只有已知上限时才算得出比例；否则返回 null，UI 不画进度条。
  double? get remainingRatio {
    final l = limitValue;
    if (l == null || l <= 0) return null;
    return ((remaining ?? (l - (used ?? 0))) / l).clamp(0.0, 1.0);
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'account_id': accountId,
        'metric': metric,
        'kind': kind.name,
        'unit': unit,
        'window': window,
        'limit_value': limitValue,
        'used': used,
        'remaining': remaining,
        'reset_at': resetAt,
        'source': source.name,
        'confidence': confidence.name,
        'status': status.name,
      };

  static QuotaWindow fromMap(Map<String, Object?> m) => QuotaWindow(
        id: m['id'] as String,
        accountId: m['account_id'] as String,
        metric: m['metric'] as String,
        kind: WindowKind.values.byName(m['kind'] as String),
        unit: m['unit'] as String,
        window: m['window'] as String,
        limitValue: (m['limit_value'] as num?)?.toDouble(),
        used: (m['used'] as num?)?.toDouble(),
        remaining: (m['remaining'] as num?)?.toDouble(),
        resetAt: m['reset_at'] as int?,
        source: QuotaSource.values.byName(m['source'] as String? ?? 'api'),
        confidence: Confidence.values.byName(m['confidence'] as String? ?? 'exact'),
        status: WindowStatus.values.byName(m['status'] as String? ?? 'unknown'),
      );
}

/// 一次签到尝试。
class CheckinRun {
  const CheckinRun({
    required this.id,
    required this.accountId,
    required this.startedAt,
    required this.status,
    this.gain,
    this.message,
  });

  final String id;
  final String accountId;
  final int startedAt;

  /// ok | already | skipped | captcha | failed
  final String status;
  final double? gain;
  final String? message;

  Map<String, Object?> toMap() => {
        'id': id,
        'account_id': accountId,
        'started_at': startedAt,
        'status': status,
        'gain': gain,
        'message': message,
      };

  static CheckinRun fromMap(Map<String, Object?> m) => CheckinRun(
        id: m['id'] as String,
        accountId: m['account_id'] as String,
        startedAt: m['started_at'] as int,
        status: m['status'] as String,
        gain: (m['gain'] as num?)?.toDouble(),
        message: m['message'] as String?,
      );
}