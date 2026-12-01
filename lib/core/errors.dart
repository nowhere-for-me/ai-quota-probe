/// 统一的取数失败类型。**任何失败都不能把数值写成 0**。
sealed class ProviderError implements Exception {
  const ProviderError(this.message);

  final String message;

  /// 给用户看的一句话。
  String get userHint;
}

/// 401/403：凭据失效，需要重新登录或换 Key。
class AuthExpired extends ProviderError {
  const AuthExpired([super.message = 'credentials expired']);

  @override
  String get userHint => '登录已过期，点这里重新登录';
}

/// 429：被限流，本次跳过。
class RateLimited extends ProviderError {
  const RateLimited([super.message = 'rate limited']);

  @override
  String get userHint => '请求太频繁，稍后再试';
}

/// Cloudflare 挑战、IP 封禁等。
class Blocked extends ProviderError {
  const Blocked([super.message = 'blocked']);

  @override
  String get userHint => '被平台拦截，建议重新登录或换网络';
}

/// 字段缺失 / 改版：保留旧值，标 unknown。
class ParseFailed extends ProviderError {
  const ParseFailed([super.message = 'parse failed']);

  @override
  String get userHint => '接口格式变了，数据暂时不可用';
}

/// 超时 / DNS / 断网。
///
/// [retryable] 区分两种失败：连不上（可以立刻重试）与「连上了但响应太慢」
/// （重试只会让用户多等一个超时周期）。
class NetworkError extends ProviderError {
  const NetworkError([super.message = 'network error', this.retryable = true]);

  final bool retryable;

  @override
  String get userHint => '网络异常，显示的是上次的数据';
}

/// HTTP 状态码 → 错误类型。
ProviderError errorForStatus(int? status) => switch (status) {
      401 || 403 => const AuthExpired(),
      429 => const RateLimited(),
      503 => const Blocked(),
      _ => const ParseFailed(),
    };