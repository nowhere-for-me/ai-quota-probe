import 'package:dio/dio.dart';

import '../checkin/workbuddy_oauth.dart';
import '../core/errors.dart';
import '../core/models.dart';
import 'http.dart';
import 'quota_provider.dart';

/// WorkBuddy / CodeBuddy 积分包查询。
///
///   POST {domain}/v2/billing/meter/get-user-resource
///   body: {PageNumber, PageSize, ProductCode:"p_tcaca", Status:[0,3], 有效期范围}
/// 响应：data.Response.Data.Accounts[]，每项是一个积分包。
class WorkBuddyProvider implements QuotaProvider {
  @override
  String get id => 'workbuddy';
  @override
  String get displayName => 'WorkBuddy';
  @override
  AuthKind get authKind => AuthKind.session;
  @override
  List<String> get windowHints => ['credits'];

  @override
  Future<List<QuotaWindow>> fetch(AccountCtx ctx) async {
    final cred = WorkBuddyCredential.parse(ctx.secret ?? '');
    final now = DateTime.now();
    final fmt = (DateTime d) =>
        '${d.year}-${_p(d.month)}-${_p(d.day)} ${_p(d.hour)}:${_p(d.minute)}:${_p(d.second)}';

    final Response<dynamic> res;
    try {
      res = await ctx.dio.post<dynamic>(
        'https://${cred.domain}/v2/billing/meter/get-user-resource',
        data: {
          'PageNumber': 1,
          'PageSize': 100,
          'ProductCode': 'p_tcaca',
          'Status': [0, 3],
          'PackageEndTimeRangeBegin': fmt(now),
          'PackageEndTimeRangeEnd': fmt(now.add(const Duration(days: 4000))),
        },
        options: Options(
          headers: {
            'Authorization': 'Bearer ${cred.accessToken}',
            'Accept': 'application/json',
            'Content-Type': 'application/json',
            if (cred.uid != null) 'X-User-Id': cred.uid!,
            'X-Domain': cred.domain,
            if (cred.enterpriseId != null) 'X-Enterprise-Id': cred.enterpriseId!,
            if (cred.enterpriseId != null) 'X-Tenant-Id': cred.enterpriseId!,
          },
          responseType: ResponseType.json,
          validateStatus: (_) => true,
          receiveTimeout: const Duration(seconds: 35),
        ),
      );
    } on DioException catch (e) {
      throw translateDioError(e);
    }

    if (res.statusCode != 200) throw errorForStatus(res.statusCode);

    final body = res.data is Map
        ? Map<String, dynamic>.from(res.data as Map)
        : <String, dynamic>{};
    if (parseNumber(body['code']) != 0) {
      throw const ParseFailed('WorkBuddy 未返回成功的积分响应');
    }
    return parseUserResource(body, ctx.account.id);
  }

  static String _p(int n) => n.toString().padLeft(2, '0');

  /// 递归找键名（忽略大小写）对应的数组，最多下钻 5 层。
  static List<dynamic>? _findList(Object? node, String key, [int depth = 0]) {
    if (depth > 5) return null;
    if (node is! Map) return null;
    for (final e in node.entries) {
      if (e.key.toString().toLowerCase() == key && e.value is List) {
        return e.value as List;
      }
    }
    for (final v in node.values) {
      final found = _findList(v, key, depth + 1);
      if (found != null) return found;
    }
    return null;
  }

  static List<QuotaWindow> parseUserResource(
    Map<String, dynamic> body,
    String accountId,
  ) {
    // 响应套了几层信封（data.Response.Data.Accounts），但层级/大小写会变，
    // 这里递归找第一个像 Accounts 的数组。
    final accounts = _findList(body, 'accounts');
    if (accounts == null) {
      throw const ParseFailed('Accounts 缺失');
    }

    double total = 0;
    double used = 0;
    double remaining = 0;
    for (final a in accounts) {
      if (a is! Map) throw const ParseFailed('Accounts 积分包格式错误');
      // 循环额度看 Cycle*，赠送包看 Capacity*
      double? pick(String a1, String a2) => parseNumber(a[a1]) ?? parseNumber(a[a2]);

      final capTotal = pick('CapacitySizePrecise', 'CapacitySize');
      final capUsed = pick('CapacityUsedPrecise', 'CapacityUsed');
      final capRemain = pick('CapacityRemainPrecise', 'CapacityRemain');
      final cycTotal = pick('CycleCapacitySizePrecise', 'CycleCapacitySize');
      final cycUsed = pick('CycleCapacityUsedPrecise', 'CycleCapacityUsed');
      final cycRemain = pick('CycleCapacityRemainPrecise', 'CycleCapacityRemain');

      if (capRemain == null && cycRemain == null) {
        throw const ParseFailed('Accounts 积分包缺少剩余额度');
      }
      total += (capTotal ?? 0) + (cycTotal ?? 0);
      used += (capUsed ?? 0) + (cycUsed ?? 0);
      remaining += (capRemain ?? 0) + (cycRemain ?? 0);
    }

    return [
      QuotaWindow(
        id: '${accountId}_credits',
        accountId: accountId,
        metric: 'credits',
        kind: WindowKind.credits,
        unit: '积分',
        window: 'balance',
        limitValue: total > 0 ? total : null,
        used: total > 0 ? used : null,
        remaining: remaining,
        source: QuotaSource.api,
        status: WindowStatus.ok,
      ),
    ];
  }
}
