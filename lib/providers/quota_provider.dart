import 'package:dio/dio.dart';

import '../core/errors.dart';
import '../core/models.dart';

/// 一次取数的上下文：账号 + 解密后的凭据 + 预置好 UA/Cookie 的 dio。
class AccountCtx {
  const AccountCtx({
    required this.account,
    required this.dio,
    this.secret,
  });

  final Account account;
  final Dio dio;

  /// API Key 或 Cookie 串；会话类平台是 cookie 字符串。
  final String? secret;
}

/// 每个平台实现一个。新增平台只写这类文件 + 注册。
abstract class QuotaProvider {
  /// 唯一 id，如 `deepseek`。
  String get id;

  /// 展示名。
  String get displayName;

  AuthKind get authKind;

  /// 该平台会出现哪些窗口，用于添加账号时提示。
  List<String> get windowHints;

  /// 取数。失败必须抛 [ProviderError]，不要返回空列表冒充成功。
  Future<List<QuotaWindow>> fetch(AccountCtx ctx);
}

/// 平台注册表。
class ProviderRegistry {
  ProviderRegistry([Iterable<QuotaProvider> initial = const []]) {
    for (final p in initial) {
      register(p);
    }
  }

  final Map<String, QuotaProvider> _byId = {};

  void register(QuotaProvider p) {
    if (_byId.containsKey(p.id)) {
      throw StateError('provider 重复注册：${p.id}');
    }
    _byId[p.id] = p;
  }

  QuotaProvider? byId(String id) => _byId[id];

  List<QuotaProvider> get all => List.unmodifiable(_byId.values);

  List<QuotaProvider> get enabled => all;

  int get length => _byId.length;
}

/// 把 Dio 的异常翻译成我们的错误类型。
ProviderError translateDioError(DioException e) {
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.connectionError:
      return const NetworkError();
    case DioExceptionType.receiveTimeout:
      // 已经连上了，只是响应慢；再重试只会多等一个超时周期
      return const NetworkError('响应超时', false);
    case DioExceptionType.badResponse:
      return errorForStatus(e.response?.statusCode);
    default:
      return const NetworkError();
  }
}