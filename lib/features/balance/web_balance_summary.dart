import 'dart:convert';

import '../../core/credential_endpoint.dart';

const _usageFields = {
  'remaining': '剩余额度',
  'data.remaining': '剩余额度',
  'data.total': '总额度',
  'data.used': '已用额度',
  'data.balance': '余额',
  'data.quota': '额度（原始单位）',
  'data.usagePercent': '使用比例（%）',
};

// The page receives only these numeric fields. Neither field labels nor paths
// displayed to the user come from the server.
const webBalanceFields = <String, Map<String, String>>{
  '/api/user/self': {'data.quota': '剩余额度（原始单位）', 'data.used_quota': '已用额度（原始单位）'},
  '/v1/dashboard/billing/subscription': {'hard_limit_usd': '额度上限（USD）'},
  '/v1/credits': {'data.total_credits': '总额度', 'data.total_usage': '已用额度'},
  '/api/v1/usage': _usageFields,
  '/api/v2/usage': _usageFields,
  '/tokenplan/personal/api/v2/usage': _usageFields,
};

bool isBalanceOrigin(String baseUrl, String? currentUrl) {
  final base = credentialEndpoint(baseUrl);
  final current = Uri.tryParse(currentUrl ?? '');
  if (base == null || current == null || current.scheme != 'https' ||
      current.host.isEmpty || current.authority.contains('@')) return false;
  try {
    return current.origin == base.origin;
  } on FormatException {
    return false;
  }
}

String formatWebBalance(String path, Object? raw) {
  const failed = '读取失败，未取得余额。';
  final fields = webBalanceFields[path];
  if (fields == null || raw is! String || raw.length > 4096) return failed;
  Object? result;
  try {
    result = jsonDecode(raw);
  } on FormatException {
    return failed;
  }
  if (result is! Map) return failed;
  final status = result['status'];
  if (status is! int || status < 100 || status > 599) return failed;
  final prefix = '$path → HTTP $status';
  if (status < 200 || status >= 300) return prefix;
  final values = result['values'];
  final lines = <String>[];
  if (values is Map) {
    for (final entry in fields.entries) {
      final n = values[entry.key];
      if (n is num && n.isFinite) lines.add('${entry.value}：$n');
    }
  }
  return '$prefix\n${lines.isEmpty ? '没有可识别的余额字段' : lines.join('\n')}';
}
